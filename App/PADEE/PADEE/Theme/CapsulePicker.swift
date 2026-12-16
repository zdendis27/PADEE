//
//  CapsulePicker.swift
//  PADEE
//
//  Přepínač ve tvaru kapsle z wireframů (Vše / Výhry / Nedohrané):
//  krémový podklad a vybraná položka jako bílá kapsle se stínem.
//  Systémový `.segmented` Picker vypadá jinak, proto vlastní.
//

import SwiftUI

struct CapsulePicker<Value: Hashable>: View {
    let options: [Value]
    @Binding var selection: Value
    /// Jak se která hodnota jmenuje.
    let title: (Value) -> String

    /// Sdílené „jméno“ pro animaci: bílá kapsle plynule přejede k nové položce.
    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.self) { option in
                let isSelected = option == selection
                Button {
                    withAnimation(.snappy) { selection = option }
                } label: {
                    Text(title(option))
                        .font(.subheadline.weight(isSelected ? .semibold : .regular))
                        .foregroundStyle(isSelected ? Color.primary : Color(hex: 0x3A3A3C))
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(.white)
                                    .shadow(color: .black.opacity(0.08), radius: 4, y: 2)
                                    .matchedGeometryEffect(id: "selection", in: namespace)
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(PadeeTheme.chip, in: .capsule)
    }
}
