import SwiftUI
import PhotosUI
import AVKit

@main struct FloatRef: App {
    var body: some Scene { WindowGroup { Editor().preferredColorScheme(.dark) } }
}

struct Surface: UIViewRepresentable {
    let model: Reference
    func makeUIView(context: Context) -> UIView { model.view }
    func updateUIView(_ uiView: UIView, context: Context) {}
}

final class Reference: NSObject, ObservableObject, AVPictureInPictureSampleBufferPlaybackDelegate, AVPictureInPictureControllerDelegate {
    final class Display: UIView {
        override class var layerClass: AnyClass { AVSampleBufferDisplayLayer.self }
    }
    let view = Display()
    var screen: AVSampleBufferDisplayLayer { view.layer as! AVSampleBufferDisplayLayer }
    var controller: AVPictureInPictureController?
    var observation: NSKeyValueObservation?
    var photo: UIImage?
    @Published var zoom: CGFloat = 1
    @Published var offset = CGSize.zero
    @Published var message = "Chọn ảnh để bắt đầu"
    @Published var ready = false
    @Published var active = false
    var paused = false
    override init() {
        super.init()
        screen.videoGravity = .resizeAspect
        guard AVPictureInPictureController.isPictureInPictureSupported() else {
            message = "Thiết bị chưa hỗ trợ PiP"
            return
        }
        let source = AVPictureInPictureController.ContentSource(sampleBufferDisplayLayer: screen, playbackDelegate: self)
        let pip = AVPictureInPictureController(contentSource: source)
        pip.delegate = self
        controller = pip
        observation = pip.observe(\.isPictureInPicturePossible, options: [.initial,.new]) { [weak self] p,_ in
            DispatchQueue.main.async { self?.ready = p.isPictureInPicturePossible }
        }
    }
    func reset() { zoom = 1; offset = .zero; draw() }
    func scale(_ value: CGFloat) {
        let old = zoom
        zoom = min(10,max(1,value))
        offset = CGSize(width: offset.width*zoom/old,height: offset.height*zoom/old)
        draw()
    }
    func draw() {
        guard let photo else { return }
        let aspect = photo.size.width/photo.size.height
        let w = Int(1080*min(1,aspect)/2)*2, h = Int(1080*min(1,1/aspect)/2)*2
        var pixel: CVPixelBuffer?
        let attrs = [kCVPixelBufferIOSurfacePropertiesKey as String: [:] as [String:Any]] as CFDictionary
        guard CVPixelBufferCreate(nil,w,h,kCVPixelFormatType_32BGRA,attrs,&pixel) == 0, let pixel else { message = "Không tạo được khung ảnh"; return }
        CVPixelBufferLockBaseAddress(pixel,[])
        do {
            defer { CVPixelBufferUnlockBaseAddress(pixel,[]) }
            guard let ctx = CGContext(data: CVPixelBufferGetBaseAddress(pixel),width:w,height:h,bitsPerComponent:8,bytesPerRow:CVPixelBufferGetBytesPerRow(pixel),space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return }
            let a = CGFloat(w), b = CGFloat(h)
            ctx.translateBy(x:0,y:b)
            ctx.scaleBy(x:1,y:-1)
            UIGraphicsPushContext(ctx)
            let limit = (zoom-1)/2
            let x = max(-limit,min(limit,offset.width)), y = max(-limit,min(limit,offset.height))
            if x != offset.width || y != offset.height { offset = CGSize(width:x,height:y) }
            photo.draw(in:CGRect(x:(x-limit)*a,y:(y-limit)*b,width:a*zoom,height:b*zoom))
            UIGraphicsPopContext()
        }
        var desc: CMVideoFormatDescription?
        CMVideoFormatDescriptionCreateForImageBuffer(allocator:nil,imageBuffer:pixel,formatDescriptionOut:&desc)
        guard let desc else { return }
        var time = CMSampleTimingInfo(duration:.invalid,presentationTimeStamp:CMClockGetTime(CMClockGetHostTimeClock()),decodeTimeStamp:.invalid)
        var sample: CMSampleBuffer?
        CMSampleBufferCreateReadyWithImageBuffer(allocator:nil,imageBuffer:pixel,formatDescription:desc,sampleTiming:&time,sampleBufferOut:&sample)
        guard let sample else { return }
        if let list = CMSampleBufferGetSampleAttachmentsArray(sample,createIfNecessary:true) {
            let dict = unsafeBitCast(CFArrayGetValueAtIndex(list,0),to:CFMutableDictionary.self)
            CFDictionarySetValue(dict,Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),Unmanaged.passUnretained(kCFBooleanTrue!).toOpaque())
        }
        if screen.status == .failed { screen.flush() }
        screen.enqueue(sample)
    }
    func toggle() {
        if active { controller?.stopPictureInPicture(); return }
        do {
            let audio = AVAudioSession.sharedInstance()
            try audio.setCategory(.playback,mode:.moviePlayback,options:[.mixWithOthers])
            try audio.setActive(true)
            draw()
            controller?.startPictureInPicture()
        } catch { message = error.localizedDescription }
    }
    func pictureInPictureControllerDidStartPictureInPicture(_ p: AVPictureInPictureController) { active = true; message = "Hãy chuyển sang ibisPaint" }
    func pictureInPictureControllerDidStopPictureInPicture(_ p: AVPictureInPictureController) {
        active = false; message = "Đã đóng PiP"
        try? AVAudioSession.sharedInstance().setActive(false)
        draw()
    }
    func pictureInPictureController(_ p: AVPictureInPictureController, failedToStartPictureInPictureWithError error: Error) { message = error.localizedDescription }
    func pictureInPictureController(_ p: AVPictureInPictureController, setPlaying playing: Bool) { paused = !playing; p.invalidatePlaybackState() }
    func pictureInPictureControllerIsPlaybackPaused(_ p: AVPictureInPictureController) -> Bool { paused }
    func pictureInPictureControllerTimeRangeForPlayback(_ p: AVPictureInPictureController) -> CMTimeRange {
        CMTimeRange(start:CMTimeSubtract(CMClockGetTime(CMClockGetHostTimeClock()),CMTime(seconds:3600,preferredTimescale:600)),duration:CMTime(seconds:7200,preferredTimescale:600))
    }
    func pictureInPictureController(_ p: AVPictureInPictureController, didTransitionToRenderSize newRenderSize: CMVideoDimensions) { draw() }
    func pictureInPictureController(_ p: AVPictureInPictureController, skipByInterval interval: CMTime, completion completionHandler: @escaping () -> Void) {
        scale(zoom * (interval.seconds > 0 ? 1.25 : 0.8))
        completionHandler()
    }
}

struct Editor: View {
    @StateObject var ref = Reference()
    @State var item: PhotosPickerItem?
    @State var start: CGSize?
    @State var initial: CGFloat?
    var body: some View {
        VStack(spacing:18) {
            HStack {
                Text("FloatRef").font(.title.bold())
                Spacer()
                PhotosPicker(selection:$item,matching:.images) { Label("Chọn ảnh",systemImage:"photo") }
            }
            GeometryReader { g in
                Surface(model:ref).frame(width:g.size.width,height:g.size.height)
                    .contentShape(Rectangle())
                    .gesture(DragGesture().onChanged { v in
                        guard let photo = ref.photo else { return }
                        let s = min(g.size.width/photo.size.width,g.size.height/photo.size.height)
                        let origin = start ?? ref.offset
                        start = origin
                        ref.offset = CGSize(width:origin.width+v.translation.width/(s*photo.size.width),height:origin.height+v.translation.height/(s*photo.size.height))
                        ref.draw()
                    }.onEnded { _ in start = nil })
                    .simultaneousGesture(MagnificationGesture().onChanged { v in
                        let base = initial ?? ref.zoom
                        initial = base
                        ref.scale(base*v)
                    }.onEnded { _ in initial = nil })
            }.clipShape(RoundedRectangle(cornerRadius:24))
            Text(ref.message).font(.footnote).foregroundStyle(.secondary)
            HStack(spacing:24) {
                Button("−") { ref.scale(ref.zoom/1.25) }
                Button("\(Int(ref.zoom*100))%") { ref.reset() }
                Button("+") { ref.scale(ref.zoom*1.25) }
            }.font(.title3.bold()).padding().background(.ultraThinMaterial,in:Capsule()).disabled(ref.photo == nil)
            Button(ref.active ? "Đóng PiP" : "Mở cửa sổ nổi") { ref.toggle() }
                .buttonStyle(.borderedProminent).controlSize(.large).disabled(!ref.active && (!ref.ready || ref.photo == nil))
        }.padding().tint(Color(red:0.67,green:0.55,blue:1))
        .background(LinearGradient(colors:[Color.indigo.opacity(0.4),.black],startPoint:.topLeading,endPoint:.bottom))
        .task(id:item) {
            guard let item else { return }
            guard let data = try? await item.loadTransferable(type:Data.self), let image = UIImage(data:data) else { ref.message = "Không đọc được ảnh"; return }
            guard !Task.isCancelled else { return }
            ref.photo = image
            ref.message = "Chụm hai ngón để thu phóng · Kéo để căn ảnh"
            ref.reset()
        }
    }
}
