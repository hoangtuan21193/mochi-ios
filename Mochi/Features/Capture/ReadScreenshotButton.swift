import PhotosUI
import SwiftUI
import Vision

/// "Read a screenshot" at the top of Buy and Sell: a picture of the order
/// page is read on the phone and fills the form around it. Nothing is saved
/// until the form's own button, and the line under it says what to check.
struct ReadScreenshotButton: View {
    @Environment(Store.self) private var store
    /// Which form it sits in: a sale's page has nothing for Buy.
    let selling: Bool
    /// Kept by the form: finding the thing sold redraws Sell around it, and
    /// the line would go with the old button.
    @Binding var note: OrderFill.Note?
    let fill: (OrderFill) -> Void
    @State private var picked: PhotosPickerItem?
    @State private var reading = false

    var body: some View {
        VStack(alignment: .leading, spacing: Organic.Space.s) {
            PhotosPicker(selection: $picked, matching: .images) {
                Banner(text: reading ? "Reading the screenshot…" : "Read a screenshot of the order",
                       action: reading ? nil : "Choose", symbol: "text.viewfinder",
                       detail: "Read on your device, saved only by you")
            }
            .buttonStyle(.plain)
            .disabled(reading)
            if let note, !reading { line(note) }
        }
        .onChange(of: picked) { _, item in
            guard let item else { return }
            picked = nil
            reading = true
            Task {
                let lines = await Self.lines(in: try? await item.loadTransferable(type: Data.self))
                let read = OrderParser.parse(lines, channels: store.data.channels.map(\.name))
                    .fill(selling: selling, currency: store.currency.code, today: .now)
                reading = false
                note = read.note
                fill(read)
            }
        }
    }

    @ViewBuilder private func line(_ note: OrderFill.Note) -> some View {
        switch note {
        case .filled: HelpText("Filled in from the screenshot. Check each field.", tone: .positive)
        case .unsure: HelpText("The page does not say if it was sold or bought. Check the amounts.", tone: .warning)
        case .nothingRead: HelpText("No order found on this picture. Type it in, or try another.", tone: .warning)
        case .otherKind:
            HelpText(selling ? "This page is of something you bought. Nothing was filled in."
                             : "This page is of something you sold. Nothing was filled in.", tone: .warning)
        case .foreignMoney(let code): HelpText("The amounts are in \(code), so they are left for you to type.", tone: .warning)
        }
    }

    /// The page's lines as Vision reads them. Not `ReceiptReader.read`: a
    /// screenshot is flat already, and looking for a sheet of paper on it
    /// finds the photo of the thing for sale. Japanese goes first whatever the
    /// book's language: it reads English too, and these pages are one or the
    /// other.
    private static func lines(in picture: Data?) async -> [String] {
        guard let picture, let image = UIImage(data: picture) else { return [] }
        return await Task.detached(priority: .userInitiated) {
            // From the file, so a photo of a computer's screen keeps the way up it was taken.
            ReceiptReader.rows(in: VNImageRequestHandler(data: picture), languages: ["ja-JP", "en-US"],
                               aspect: ReceiptReader.uprightAspect(image)).map(\.text)
        }.value
    }
}
