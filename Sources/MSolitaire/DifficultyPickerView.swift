// DifficultyPickerView.swift — 상단 난이도 배지에서 여는 선택 상자.

import SwiftUI
import MSolitaireKit

/// 지금 게임에서 고를 수 있는 난이도 목록. 지금 난이도에 체크를 둔다.
/// 팝오버와 `--shots` 표본 렌더가 같은 뷰를 쓴다.
struct DifficultyPickerView: View {
    @ObservedObject var controller: GameController
    let variants: [StatVariant]
    let onPick: (StatVariant) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(L("menu.difficulty"))
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Palette.textDim)
                .padding(.horizontal, 8)
                .padding(.bottom, 4)

            ForEach(variants) { variant in
                Button {
                    onPick(variant)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 9, weight: .bold))
                            .opacity(controller.isCurrentVariant(variant) ? 1 : 0)
                        Text(L(variant.titleKey))
                            .font(.system(size: 12))
                        Spacer(minLength: 12)
                        DifficultyBadge(tier: variant.tier, compact: true)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(6)
        .frame(minWidth: 210)
    }
}
