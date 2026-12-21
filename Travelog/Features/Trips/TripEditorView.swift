import SwiftUI

struct TripEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: AppStore

    private let original: Trip?

    @State private var title: String
    @State private var destinationName: String
    @State private var companions: String
    @State private var summary: String
    @State private var startDate: LocalDate
    @State private var endDate: LocalDate
    @State private var timeZoneID: String
    @State private var colorToken: String
    @State private var placeLocation: PlaceLocation?
    @State private var validationMessage: String?

    init(trip: Trip? = nil) {
        self.original = trip
        let today = LocalDate(Date(), in: TimeZone.current)
        _title = State(initialValue: trip?.title ?? "")
        _destinationName = State(initialValue: trip?.destinationName ?? "")
        _companions = State(initialValue: trip?.companions ?? "")
        _summary = State(initialValue: trip?.summary ?? "")
        _startDate = State(initialValue: trip?.startLocalDate ?? today)
        _endDate = State(initialValue: trip?.endLocalDate ?? today.adding(days: 4))
        _timeZoneID = State(initialValue: trip?.timeZoneID ?? TimeZone.current.identifier)
        _colorToken = State(initialValue: trip?.colorToken ?? TripPalette.teal.rawValue)
        _placeLocation = State(initialValue: trip?.placeLocation)
    }

    var body: some View {
        Form {
            Section("基本信息") {
                TextField("旅程名称，例如：东京五日", text: $title)
                PlaceLocationField(
                    placeholder: "目的地，例如：东京",
                    locationName: $destinationName,
                    placeLocation: $placeLocation,
                    suggestedCenter: placeLocation?.coordinate
                )
                TextField("同行的人（可选）", text: $companions)
            }

            Section("日期与时区") {
                DatePicker("出发日期", selection: localDateBinding($startDate), displayedComponents: .date)
                DatePicker("返程日期", selection: localDateBinding($endDate), displayedComponents: .date)
                Picker("旅行时区", selection: $timeZoneID) {
                    ForEach(AppTimeZones.options(including: timeZoneID), id: \.self) { id in
                        Text(AppTimeZones.label(id)).tag(id)
                    }
                }
                .pickerStyle(.navigationLink)

                Text("行程日期按旅行当地日历日计算；记录和预订也会使用这里选择的时区。")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
            }

            Section("封面颜色") {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(TripPalette.allCases) { palette in
                            paletteButton(palette)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }

            Section("旅程简介") {
                TextField("用一两句话记下这次旅行的期待（可选）", text: $summary, axis: .vertical)
                    .lineLimit(3...7)
            }
        }
        .themedForm()
        .navigationTitle(original == nil ? "新建旅程" : "编辑旅程")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("取消") { dismiss() }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("保存") { save() }
                    .fontWeight(.semibold)
            }
        }
        .alert("还不能保存", isPresented: validationPresented) {
            Button("好", role: .cancel) { validationMessage = nil }
        } message: {
            Text(validationMessage ?? "")
        }
    }

    private func paletteButton(_ palette: TripPalette) -> some View {
        let selected = colorToken == palette.rawValue
        return Button {
            colorToken = palette.rawValue
            Haptics.selection()
        } label: {
            HStack(spacing: 6) {
                Circle()
                    .fill(palette.colors[1])
                    .frame(width: 10, height: 10)
                Text(palette.name)
                    .font(.subheadline.weight(selected ? .semibold : .regular))
            }
            .foregroundStyle(Theme.textPrimary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(selected ? palette.colors[1].opacity(0.18) : Theme.surfaceAlt)
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .stroke(selected ? palette.colors[1] : Color.clear, lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func localDateBinding(_ localDate: Binding<LocalDate>) -> Binding<Date> {
        Binding(
            get: { localDate.wrappedValue.date(in: TimeZone.current, hour: 12) ?? Date() },
            set: { newValue in localDate.wrappedValue = LocalDate(newValue, in: TimeZone.current) }
        )
    }

    private var validationPresented: Binding<Bool> {
        Binding(
            get: { validationMessage != nil },
            set: { presented in if !presented { validationMessage = nil } }
        )
    }

    private func save() {
        let cleanTitle = title.trimmed
        let cleanDestination = destinationName.trimmed
        guard !cleanTitle.isEmpty else {
            validationMessage = "请给这段旅程起一个名字。"
            return
        }
        guard !cleanDestination.isEmpty else {
            validationMessage = "请填写目的地。"
            return
        }
        guard endDate >= startDate else {
            validationMessage = "返程日期不能早于出发日期。"
            return
        }
        guard TimeZone(identifier: timeZoneID) != nil else {
            validationMessage = "请选择一个有效的时区。"
            return
        }

        if var trip = original {
            trip.title = cleanTitle
            trip.destinationName = cleanDestination
            trip.startLocalDate = startDate
            trip.endLocalDate = endDate
            trip.timeZoneID = timeZoneID
            trip.companions = companions.trimmed
            trip.summary = summary.trimmed
            trip.colorToken = colorToken
            trip.placeLocation = placeLocation
            store.updateTrip(trip)
        } else {
            let trip = Trip(
                title: cleanTitle,
                destinationName: cleanDestination,
                startLocalDate: startDate,
                endLocalDate: endDate,
                timeZoneID: timeZoneID,
                companions: companions.trimmed,
                summary: summary.trimmed,
                colorToken: colorToken,
                placeLocation: placeLocation
            )
            store.addTrip(trip)
        }
        if let message = store.takeSaveError() {
            validationMessage = message
            return
        }
        Haptics.success()
        dismiss()
    }
}
