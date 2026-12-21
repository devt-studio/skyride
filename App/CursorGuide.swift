import SwiftUI
import CoreMedia
import CoreImage

/// A local illustration rendered through the same video compositor as Live.
struct CursorGuide: View {
    @Environment(\.dismiss) private var dismiss
    @State private var samples: [UIImage] = []
    private let ink = Color(red: 0.025, green: 0.23, blue: 0.21)

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 17) {
                    Text("작은 창에서 보는 커서").font(.title2.bold())
                    Text("다른 앱 위를 직접 따라다니는 대신, 공유 중인 화면을 작은 영상 창으로 보여 줘요.").font(.subheadline)
                    HStack(spacing: 16) {
                        ForEach(Array(samples.enumerated()), id: \.offset) { i, sample in
                            VStack(spacing: 9) {
                                Image(uiImage: sample).resizable().aspectRatio(contentMode: .fit)
                                    .clipShape(RoundedRectangle(cornerRadius: 20))
                                    .overlay(RoundedRectangle(cornerRadius: 20).stroke(ink, lineWidth: 3))
                                    .accessibilityIdentifier("cursor-frame-\(i)")
                                    .accessibilityLabel(i == 0 ? "AI 화살표 예시" : "탭 위치 표시 예시")
                                Text(i == 0 ? "AI가 가리킨 곳" : "iCTRL이 탭한 곳").font(.subheadline.bold())
                            }.frame(maxWidth: .infinity)
                        }
                    }
                    Text("예시 화면 · 실제 기기를 조작하지 않아요.").font(.footnote).foregroundStyle(.secondary)
                    Text("iCTRL이란?").font(.headline)
                    Text("같은 iPhone에서 선택한 앱을 읽고 실제 탭과 입력을 실행하는 별도 앱이에요. Skyride가 AI의 요청을 확인한 뒤 iCTRL에 전달해요.")
                    Text("Live 시작 전에 ‘커서 작은 창’을 켜세요. 실선은 실행기가 보고한 위치, 점선은 버튼 중앙으로 추정한 위치예요. 작은 창을 사용할 수 없어도 Skyride에서 최근 탭 위치를 볼 수 있어요.")
                }.font(.subheadline).padding(20)
            }.navigationTitle("커서 미리 보기").navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("닫기") { dismiss() }.accessibilityIdentifier("close-cursor") }
                .task { if samples.isEmpty { samples = Self.images() } }
        }
    }

    private static func images() -> [UIImage] {
        let fill = Color(red: 0.91, green: 0.94, blue: 0.92)
        let sample = VStack(alignment: .leading, spacing: 16) {
            Text("SAT  /  09").font(.system(size: 22, weight: .bold, design: .rounded))
            Text("주말 계획").font(.system(size: 42, weight: .bold))
            ForEach(["산책하기", "장보기", "책 읽기", "저녁 준비"], id: \.self) { task in
                HStack(spacing: 18) {
                    Image(systemName: "circle").font(.system(size: 30))
                    Text(task).font(.system(size: 29, weight: .semibold))
                }.padding(.leading, 20).frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: 82).background(.white, in: RoundedRectangle(cornerRadius: 20))
            }
            Spacer()
        }.padding(.horizontal, 22).padding(.top, 54).frame(width: 360, height: 640)
            .background(fill).foregroundStyle(Color(red: 0.025, green: 0.23, blue: 0.21))
            .environment(\.colorScheme, .light)
        guard let jpeg = ImageRenderer(content: sample).uiImage?.jpegData(compressionQuality: 0.95) else { return [] }
        let ctx = CIContext()
        return [CursorMark.Kind.aim, .reported].compactMap { kind in
            let point = CursorMark(x: kind == .aim ? 204 : 166, y: 299,
                                   in: Frame(x: 0, y: 0, width: 360, height: 640), kind: kind)
            guard let frame = CallPreview.render(jpeg, mark: point),
                  let buffer = CMSampleBufferGetImageBuffer(frame) else { return nil }
            let image = CIImage(cvPixelBuffer: buffer)
            guard let cg = ctx.createCGImage(image, from: image.extent) else { return nil }
            return UIImage(cgImage: cg)
        }
    }
}
