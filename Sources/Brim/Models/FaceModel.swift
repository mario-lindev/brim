import AVFoundation
import AppKit
import LocalAuthentication
import SwiftUI
import Vision

/// Face unlock through the built-in camera, using Apple's Vision framework on the Mac itself.
///
/// Enrolling takes a set of face samples (a Vision feature print of the face crop plus the
/// face's landmark proportions) and keeps them in the Keychain, behind Touch ID or the password.
/// Unlocking needs several frames in a row that match the samples, and a blink, so a printed
/// photo does not pass. A 2D camera is still easier to fool than real Face ID, so the Vault
/// always keeps Touch ID and the password as well.
final class FaceModel: NSObject, ObservableObject {
    enum Phase: Equatable {
        case idle
        case enrolling(Double)
        case scanning(String)
        case matched
        case failed(String)
    }

    @Published var phase: Phase = .idle
    @Published var enrolled = false
    @Published var frame: CGImage?

    static let samplesNeeded = 14
    private let service = "app.brim.face"
    private let account = "template"

    private let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "brim.face")
    private var configured = false

    // Work state, touched only on `queue`.
    private var mode: Mode = .off
    private var samples: [Sample] = []
    private var template: Template?
    private var lastSample = Date.distantPast
    private var streak = 0
    private var blink = BlinkDetector()
    private var deadline = Date()
    private var completion: ((Bool) -> Void)?
    /// Mac unlock: more matching frames in a row and always a blink.
    private var strict = false
    private var frameCount = 0

    private enum Mode { case off, enroll, verify }

    struct Sample {
        var print: VNFeaturePrintObservation
        var geometry: [Float]
    }

    /// What the Keychain holds: the feature prints, the geometry vectors and the match limits.
    private struct Template {
        var prints: [VNFeaturePrintObservation]
        var geometry: [[Float]]
        var printLimit: Float
        var geometryLimit: Float
    }

    override init() {
        super.init()
        enrolled = Keychain.read(service: service, account: account) != nil
    }

    var requireBlink: Bool { Prefs.bool(Prefs.faceRequireBlink) }

    // MARK: Enrolment

    /// Asks for Touch ID or the password first, so nobody else can enrol their face.
    func enroll() {
        let ctx = LAContext()
        ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "set up face unlock for your Brim Vault") { [weak self] ok, _ in
            guard ok else { return }
            DispatchQueue.main.async { self?.startCamera(.enroll) }
        }
    }

    func remove() {
        stop()
        Keychain.delete(service: service, account: account)
        enrolled = false
        phase = .idle
    }

    // MARK: Verification

    func verify(timeout: TimeInterval = 8, strict: Bool = false, _ done: @escaping (Bool) -> Void) {
        guard enrolled else { done(false); return }
        completion = done
        queue.async { self.strict = strict }
        startCamera(.verify, timeout: timeout)
    }

    func cancel() {
        guard mode != .off else { return }
        stop()
        phase = .idle
    }

    // MARK: Camera

    private func startCamera(_ m: Mode, timeout: TimeInterval = 30) {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: break
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] ok in
                DispatchQueue.main.async {
                    if ok { self?.startCamera(m, timeout: timeout) } else { self?.fail("Brim needs the camera for face unlock.") }
                }
            }
            return
        default:
            fail("Allow the camera for Brim in System Settings › Privacy & Security › Camera.")
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera")!)
            return
        }

        if m == .verify {
            guard let data = Keychain.read(service: service, account: account), let t = Self.decode(data) else {
                enrolled = false
                fail("Set up face unlock again.")
                return
            }
            queue.async { self.template = t }
        }

        phase = m == .enroll ? .enrolling(0) : .scanning("Looking for you…")
        queue.async { [self] in
            samples = []; streak = 0; blink = BlinkDetector(); lastSample = .distantPast
            deadline = Date().addingTimeInterval(timeout)
            mode = m
            if !configured { configure() }
            if !session.isRunning { session.startRunning() }
        }
    }

    private func configure() {
        session.sessionPreset = .vga640x480
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
                ?? AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else {
            DispatchQueue.main.async { self.fail("No camera found.") }
            return
        }
        session.addInput(input)
        let out = AVCaptureVideoDataOutput()
        out.alwaysDiscardsLateVideoFrames = true
        out.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        out.setSampleBufferDelegate(self, queue: queue)
        if session.canAddOutput(out) { session.addOutput(out) }
        configured = true
    }

    private func stop() {
        queue.async { [self] in
            mode = .off
            if session.isRunning { session.stopRunning() }
        }
        frame = nil
    }

    private func fail(_ message: String) {
        stop()
        withAnimation(Theme.quick) { phase = .failed(message) }
        completion?(false); completion = nil
    }

    // MARK: Frame processing (on `queue`)

    fileprivate func process(_ pixels: CVPixelBuffer) {
        guard mode != .off else { return }
        frameCount += 1
        let image = CIImage(cvPixelBuffer: pixels).oriented(.upMirrored)
        let ctx = CIContext(options: [.useSoftwareRenderer: false])
        guard let cg = ctx.createCGImage(image, from: image.extent) else { return }
        if frameCount % 2 == 0 { DispatchQueue.main.async { self.frame = cg } }

        if Date() > deadline {
            let m = mode
            DispatchQueue.main.async {
                self.fail(m == .enroll ? "Didn't get a clear look. Try in better light." : "Face not recognised.")
            }
            return
        }

        guard let face = Self.detect(cg) else {
            streak = 0
            status("Looking for you…")
            return
        }
        guard face.box.width > 0.22 else { status("Move a little closer"); return }

        blink.add(face.eyeOpenness)

        switch mode {
        case .enroll:
            guard face.eyeOpenness > 0.18, Date().timeIntervalSince(lastSample) > 0.18,
                  let s = Self.sample(cg, face) else { return }
            lastSample = Date()
            samples.append(s)
            let p = Double(samples.count) / Double(Self.samplesNeeded)
            DispatchQueue.main.async { withAnimation(Theme.quick) { self.phase = .enrolling(min(1, p)) } }
            if samples.count >= Self.samplesNeeded { finishEnrolment() }

        case .verify:
            guard let t = template, let s = Self.sample(cg, face) else { return }
            let printD = t.prints.compactMap { Self.distance(s.print, $0) }.min() ?? .infinity
            let geoD = t.geometry.map { Self.euclid(s.geometry, $0) }.min() ?? .infinity
            if printD <= t.printLimit && geoD <= t.geometryLimit { streak += 1 } else { streak = 0 }
            if streak >= (strict ? 5 : 3) {
                if (requireBlink || strict) && !blink.blinked {
                    status("Blink to unlock")
                } else {
                    mode = .off
                    session.stopRunning()
                    DispatchQueue.main.async {
                        withAnimation(Theme.spring) { self.phase = .matched }
                        self.frame = nil
                        self.completion?(true); self.completion = nil
                    }
                }
            } else {
                status("Hold still…")
            }

        case .off: break
        }
    }

    private func status(_ s: String) {
        guard mode == .verify else { return }
        DispatchQueue.main.async { if case .scanning(let cur) = self.phase, cur == s { return }; self.phase = .scanning(s) }
    }

    private func finishEnrolment() {
        mode = .off
        session.stopRunning()
        let t = Self.makeTemplate(samples)
        let data = Self.encode(t)
        DispatchQueue.main.async {
            guard let data else { self.fail("Couldn't save your face. Try again."); return }
            Keychain.write(data, service: self.service, account: self.account)
            self.enrolled = true
            self.frame = nil
            withAnimation(Theme.spring) { self.phase = .matched }
        }
    }

    // MARK: Vision

    struct Face {
        var box: CGRect
        var landmarks: VNFaceLandmarks2D
        var roll: CGFloat
        var eyeOpenness: CGFloat
    }

    static func detect(_ cg: CGImage) -> Face? {
        let req = VNDetectFaceLandmarksRequest()
        try? VNImageRequestHandler(cgImage: cg).perform([req])
        guard let f = req.results?.max(by: { $0.boundingBox.width < $1.boundingBox.width }),
              let lm = f.landmarks, f.confidence > 0.6 else { return nil }
        return Face(box: f.boundingBox, landmarks: lm, roll: CGFloat(f.roll?.doubleValue ?? 0),
                    eyeOpenness: eyeOpenness(lm))
    }

    /// Height over width of both eyes, averaged. About 0.25 to 0.35 open, under 0.12 shut.
    static func eyeOpenness(_ lm: VNFaceLandmarks2D) -> CGFloat {
        func ratio(_ r: VNFaceLandmarkRegion2D?) -> CGFloat? {
            guard let p = r?.normalizedPoints, p.count >= 4 else { return nil }
            let xs = p.map(\.x), ys = p.map(\.y)
            let w = xs.max()! - xs.min()!
            return w > 0 ? (ys.max()! - ys.min()!) / w : nil
        }
        let r = [ratio(lm.leftEye), ratio(lm.rightEye)].compactMap { $0 }
        return r.isEmpty ? 0 : r.reduce(0, +) / CGFloat(r.count)
    }

    /// A feature print of the face crop, levelled and greyscale, plus landmark proportions.
    static func sample(_ cg: CGImage, _ face: Face) -> Sample? {
        let w = CGFloat(cg.width), h = CGFloat(cg.height)
        var r = VNImageRectForNormalizedRect(face.box, Int(w), Int(h))
        r = r.insetBy(dx: -r.width * 0.12, dy: -r.height * 0.12).intersection(CGRect(x: 0, y: 0, width: w, height: h))
        let ci = CIImage(cgImage: cg).cropped(to: r)
            .transformed(by: CGAffineTransform(translationX: -r.midX, y: -r.midY)
                .concatenating(CGAffineTransform(rotationAngle: -face.roll)))
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0])
        let ctx = CIContext()
        guard let crop = ctx.createCGImage(ci, from: ci.extent.insetBy(dx: r.width * 0.05, dy: r.height * 0.05)) else { return nil }
        let req = VNGenerateImageFeaturePrintRequest()
        req.imageCropAndScaleOption = .scaleFill
        try? VNImageRequestHandler(cgImage: crop).perform([req])
        guard let print = req.results?.first else { return nil }
        return Sample(print: print, geometry: geometry(face.landmarks))
    }

    /// Distances between landmark centres, divided by the distance between the eyes.
    /// These stay much the same across light and expression and differ between people.
    static func geometry(_ lm: VNFaceLandmarks2D) -> [Float] {
        func c(_ r: VNFaceLandmarkRegion2D?) -> CGPoint? {
            guard let p = r?.normalizedPoints, !p.isEmpty else { return nil }
            return CGPoint(x: p.map(\.x).reduce(0, +) / CGFloat(p.count), y: p.map(\.y).reduce(0, +) / CGFloat(p.count))
        }
        func span(_ r: VNFaceLandmarkRegion2D?) -> CGFloat {
            guard let p = r?.normalizedPoints, !p.isEmpty else { return 0 }
            return (p.map(\.x).max() ?? 0) - (p.map(\.x).min() ?? 0)
        }
        guard let le = c(lm.leftEye), let re = c(lm.rightEye), let nose = c(lm.nose),
              let mouth = c(lm.outerLips), let lb = c(lm.leftEyebrow), let rb = c(lm.rightEyebrow) else { return [] }
        let d: (CGPoint, CGPoint) -> CGFloat = { hypot($0.x - $1.x, $0.y - $1.y) }
        let unit = max(d(le, re), 0.0001)
        let mid = CGPoint(x: (le.x + re.x) / 2, y: (le.y + re.y) / 2)
        let v: [CGFloat] = [d(mid, nose), d(mid, mouth), d(nose, mouth), span(lm.outerLips), span(lm.nose),
                            d(le, lb), d(re, rb), span(lm.faceContour), d(le, mouth), d(re, mouth)]
        return v.map { Float($0 / unit) }
    }

    static func distance(_ a: VNFeaturePrintObservation, _ b: VNFeaturePrintObservation) -> Float? {
        var d: Float = 0
        return (try? a.computeDistance(&d, to: b)) != nil ? d : nil
    }

    static func euclid(_ a: [Float], _ b: [Float]) -> Float {
        guard a.count == b.count, !a.isEmpty else { return .infinity }
        return sqrt(zip(a, b).map { ($0 - $1) * ($0 - $1) }.reduce(0, +))
    }

    /// The match limits come from how much your own samples vary: a little looser than your
    /// own spread, so you pass in other light, and tight enough that a different face does not.
    private static func makeTemplate(_ s: [Sample]) -> Template {
        var pd: [Float] = [], gd: [Float] = []
        for i in s.indices { for j in s.indices where j > i {
            if let d = distance(s[i].print, s[j].print) { pd.append(d) }
            gd.append(euclid(s[i].geometry, s[j].geometry))
        } }
        return Template(prints: s.map(\.print), geometry: s.map(\.geometry),
                        printLimit: limit(pd, scale: 1.15), geometryLimit: limit(gd, scale: 1.5))
    }

    static func limit(_ d: [Float], scale: Float) -> Float {
        guard !d.isEmpty else { return 0 }
        let sorted = d.sorted()
        let p90 = sorted[min(sorted.count - 1, Int(Float(sorted.count) * 0.9))]
        return p90 * scale
    }

    // MARK: Storage

    private static func encode(_ t: Template) -> Data? {
        guard let prints = try? NSKeyedArchiver.archivedData(withRootObject: t.prints, requiringSecureCoding: true) else { return nil }
        let dict: [String: Any] = ["prints": prints, "geometry": t.geometry.map { $0.map(Double.init) },
                                   "printLimit": Double(t.printLimit), "geometryLimit": Double(t.geometryLimit)]
        return try? PropertyListSerialization.data(fromPropertyList: dict, format: .binary, options: 0)
    }

    /// The typed-array unarchiver rejects feature prints (their nested time range); decode as an NSArray.
    static func unarchivePrints(_ data: Data) throws -> [VNFeaturePrintObservation]? {
        try NSKeyedUnarchiver.unarchivedObject(ofClasses: [NSArray.self, VNFeaturePrintObservation.self], from: data)
            as? [VNFeaturePrintObservation]
    }

    private static func decode(_ data: Data) -> Template? {
        guard let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let pd = dict["prints"] as? Data,
              let prints = try? FaceModel.unarchivePrints(pd),
              let geo = dict["geometry"] as? [[Double]],
              let pl = dict["printLimit"] as? Double, let gl = dict["geometryLimit"] as? Double else { return nil }
        return Template(prints: prints, geometry: geo.map { $0.map(Float.init) }, printLimit: Float(pl), geometryLimit: Float(gl))
    }
}

extension FaceModel: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let px = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        process(px)
    }
}

/// Sees a blink: eyes clearly open, then nearly shut, then open again.
struct BlinkDetector {
    private(set) var blinked = false
    private var openBaseline: CGFloat = 0
    private var sawClosed = false

    mutating func add(_ openness: CGFloat) {
        guard !blinked, openness > 0 else { return }
        openBaseline = max(openBaseline * 0.98, openness)
        guard openBaseline > 0.16 else { return }
        if openness < openBaseline * 0.55 { sawClosed = true }
        else if sawClosed && openness > openBaseline * 0.8 { blinked = true }
    }
}
