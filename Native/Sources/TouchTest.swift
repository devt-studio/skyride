import SwiftUI

struct TouchTest: View {
    @ObservedObject var phone: FlightModel
    let close: () -> Void

    var body: some View {
        ZStack {
            VStack {
                Text("화면에 손을 대지 마세요. Skyride가 가운데 버튼을 한 번 누릅니다.")
                Spacer()
                if !phone.busy && !phone.title.isEmpty {
                    Text(phone.hit ? "터치가 확인됐어요." : phone.info)
                }
                Button(phone.busy ? "취소" : "터치 테스트") {
                    if phone.busy { phone.stop() } else { phone.test() }
                }.buttonStyle(.borderedProminent)
                Button("돌아가기", action: close).disabled(phone.busy)
            }.padding()
            Circle().fill(.teal).frame(width: 114, height: 114)
                .overlay { Image(systemName: phone.hit ? "checkmark" : "hand.tap").font(.largeTitle).foregroundStyle(.white) }
                .overlay { Target(phone: phone) }
        }.toolbar(.hidden, for: .navigationBar)
    }

    private struct Target: UIViewRepresentable {
        let phone: FlightModel
        func makeUIView(context: Context) -> FlightTarget {
            let view = FlightTarget()
            view.model = phone
            phone.target = view
            return view
        }
        func updateUIView(_ view: FlightTarget, context: Context) { phone.target = view }
    }
}
