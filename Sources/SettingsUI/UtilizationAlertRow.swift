import SwiftUI

struct UtilizationAlertRow: View {
    let title: String
    let alert: UtilizationAlert
    let change: (Int?) -> Void

    var body: some View {
        GroupBox("Notifications") {
            HStack {
                Text(title)
                Spacer()
                if let current = alert.activePercent {
                    let percent = Binding<Int>(get: { current }, set: { value in
                        if (1...100).contains(value), value != current { change(value) }
                    })
                    TextField("Threshold", value: percent, format: .number.grouping(.never))
                        .frame(width: 38)
                        .multilineTextAlignment(.trailing)
                        .accessibilityLabel("\(title) threshold in percent")
                    Text("%")
                    Stepper("\(title) threshold", value: percent, in: 1...100)
                        .labelsHidden()
                        .accessibilityValue("\(current) percent")
                }
                Toggle("\(title) notification", isOn: Binding(
                    get: { alert.enabled }, set: { change($0 ? alert.percent : nil) }))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
            }
            .padding(6)
        }
    }
}
