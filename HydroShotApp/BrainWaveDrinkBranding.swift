import SwiftUI

struct BrainWaveDrinkBranding: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            BrainBrandHeader()
            HStack(spacing: 18) {
                Image("BrainWaveDrink")
                    .resizable().scaledToFit()
                    .frame(width: 100, height: 150)
                    .background(.white, in: RoundedRectangle(cornerRadius: 14))
                    .accessibilityLabel("Brain Wave grape hydrogen beverage can")
                VStack(alignment: .leading, spacing: 8) {
                    Text("BRAIN WAVE").font(.title2.bold()).foregroundStyle(.cyan)
                    Text("By H2 Bev").font(.headline)
                    Text("Hydrogen-enriched beverage")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Link(destination: URL(string: "https://h2bev.com/")!) {
                        Label("Visit H2 Bev", systemImage: "safari")
                            .font(.subheadline.weight(.semibold))
                    }
                    .tint(AppPalette.cyan)
                    .accessibilityHint("Opens the H2 Bev website in your browser")
                }
            }
        }
        .padding(14)
        .background(AppPalette.card, in: RoundedRectangle(cornerRadius: 18))
    }
}
