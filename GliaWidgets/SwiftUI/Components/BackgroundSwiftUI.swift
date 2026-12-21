import SwiftUI

struct Background: View {
    let colorType: ColorType
    let startPoint: UnitPoint
    let endPoint: UnitPoint

    init(
        _ colorType: ColorType,
        startPoint: UnitPoint = .top,
        endPoint: UnitPoint = .bottom
    ) {
        self.colorType = colorType
        self.startPoint = startPoint
        self.endPoint = endPoint
    }

    var body: some View {
        switch colorType {
        case .fill(let color):
            SwiftUI.Color(color)
        case .gradient(let colors):
            let convertedColors = colors
                .map { UIColor(cgColor: $0) }
                .map { SwiftUI.Color($0) }
            LinearGradient(
                colors: convertedColors,
                startPoint: startPoint,
                endPoint: endPoint
            )
        }
    }
}
