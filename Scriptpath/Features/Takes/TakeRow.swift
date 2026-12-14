import ScriptCore
import SwiftUI

struct TakeRow: View {
    let take: Take
    let thumbnail: URL

    var body: some View {
        HStack(spacing: 12) {
            AsyncImage(url: thumbnail) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                LinearGradient(colors: [Theme.glow[0].opacity(0.5), Theme.glow[1].opacity(0.4)], startPoint: .top, endPoint: .bottom)
                    .overlay { Image(systemName: "video").foregroundStyle(.white.opacity(0.7)) }
            }
            .frame(width: 44, height: 64)
            .clipShape(.rect(cornerRadius: 8))
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(take.createdAt, format: .dateTime.hour().minute())
                        .font(.headline)
                    if take.isStarred {
                        Image(systemName: "star.fill").foregroundStyle(.yellow).imageScale(.small)
                            .accessibilityLabel("Starred")
                    }
                }
                HStack(spacing: 8) {
                    Text(Duration.clock(take.trimmedDuration)).monospacedDigit()
                    Label {
                        Text(take.readFraction, format: .percent.precision(.fractionLength(0)))
                    } icon: {
                        Image(systemName: take.isFullyRead ? "checkmark.circle.fill" : "circle.lefthalf.filled")
                    }
                    .foregroundStyle(take.readColor)
                    if take.isRecovered {
                        Text("Recovered").foregroundStyle(Theme.adLib)
                    }
                    if take.savedToPhotos {
                        Image(systemName: "photo.badge.checkmark").accessibilityLabel("Saved to Photos")
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .accessibilityElement(children: .combine)
    }
}
