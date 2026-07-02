import Foundation
import MapKit
import SwiftData
import SwiftUI
import UIKit

struct PlaceFormView: View {
    enum Mode {
        case create(Trip)
        case edit(TripPlace)
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    private let mode: Mode

    @StateObject private var placeSearchViewModel = PlaceSearchViewModel()
    @State private var searchText = ""
    @State private var selectedSearchPlace: PlaceSearchSelection?
    @State private var isShowingSearchSuggestions = false
    @State private var isShowingMapLinkImport = false
    @State private var isShowingAdvancedOptions = false
    @State private var mapLinkText = ""
    @State private var isImportingMapLink = false
    @State private var mapLinkImportError: String?
    @State private var name: String
    @State private var category: TripPlaceCategory
    @State private var address: String
    @State private var hasVisitDate: Bool
    @State private var visitDate: Date
    @State private var notes: String
    @State private var latitudeText: String
    @State private var longitudeText: String
    @State private var sourceURL: String
    @State private var sourceProvider: String
    @State private var coordinateSource: String
    @State private var saveError: String?
    @FocusState private var focusedField: Field?

    init(mode: Mode) {
        self.mode = mode

        switch mode {
        case .create:
            _name = State(initialValue: "")
            _category = State(initialValue: .attraction)
            _address = State(initialValue: "")
            _hasVisitDate = State(initialValue: false)
            _visitDate = State(initialValue: .now)
            _notes = State(initialValue: "")
            _latitudeText = State(initialValue: "")
            _longitudeText = State(initialValue: "")
            _selectedSearchPlace = State(initialValue: nil)
            _isShowingMapLinkImport = State(initialValue: false)
            _isShowingAdvancedOptions = State(initialValue: false)
            _sourceURL = State(initialValue: "")
            _sourceProvider = State(initialValue: "")
            _coordinateSource = State(initialValue: "")
        case .edit(let place):
            _name = State(initialValue: place.name)
            _category = State(initialValue: place.category)
            _address = State(initialValue: place.address)
            _hasVisitDate = State(initialValue: place.visitDate != nil)
            _visitDate = State(initialValue: place.visitDate ?? .now)
            _notes = State(initialValue: place.notes)
            _latitudeText = State(initialValue: Self.coordinateText(from: place.latitude))
            _longitudeText = State(initialValue: Self.coordinateText(from: place.longitude))
            _selectedSearchPlace = State(initialValue: Self.searchSelection(from: place))
            _isShowingMapLinkImport = State(initialValue: false)
            _isShowingAdvancedOptions = State(initialValue: false)
            _sourceURL = State(initialValue: place.sourceURL ?? "")
            _sourceProvider = State(initialValue: place.sourceProvider ?? "")
            _coordinateSource = State(initialValue: place.coordinateSource ?? "")
        }
    }

    var body: some View {
        Form {
            placeInputSection

            if let selectedPlaceSummary {
                selectedPlaceSummarySection(selectedPlaceSummary)
            }

            placeNameSection
            categorySection
            visitTimeSection
            notesSection
            advancedOptionsSection
            feedbackSection
        }
        .navigationTitle(navigationTitle)
        .navigationBarTitleDisplayMode(.inline)
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(AppTheme.Colors.screenBackground)
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {
                    dismiss()
                }
                .accessibilityLabel("取消编辑地点")
            }

            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    save()
                }
                .disabled(!canSave)
                .accessibilityLabel("保存地点")
                .accessibilityHint(saveAccessibilityHint)
            }

            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    focusedField = nil
                }
                .accessibilityLabel("收起键盘")
            }
        }
        .onChange(of: searchText) { _, newValue in
            handleSearchTextChange(newValue)
        }
    }

    private var navigationTitle: String {
        switch mode {
        case .create:
            "添加地点"
        case .edit:
            "编辑地点"
        }
    }

    private var placeInputSection: some View {
        Section {
            searchField
            searchSuggestionsContent
            mapLinkImportDisclosure
        } header: {
            Text("地点输入")
        } footer: {
            Text("搜索地点或导入地图链接后，会自动填入名称、地址和坐标。")
        }
    }

    private var searchField: some View {
        HStack(spacing: AppTheme.Spacing.small) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            TextField("搜索地点或地址", text: $searchText)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .focused($focusedField, equals: .search)
                .submitLabel(.search)

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("清除地点搜索")
            }
        }
    }

    @ViewBuilder
    private var searchSuggestionsContent: some View {
        if isShowingSearchSuggestions {
            switch placeSearchViewModel.state {
            case .idle:
                EmptyView()
            case .searching:
                ProgressView("搜索中...")
            case .results:
                ForEach(Array(placeSearchViewModel.suggestions.prefix(5))) { suggestion in
                    Button {
                        selectSearchSuggestion(suggestion)
                    } label: {
                        PlaceSearchSuggestionRow(suggestion: suggestion)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(suggestion.title)，\(suggestion.subtitle)")
                }
            case .noResults:
                Label("没有找到匹配地点，请尝试更具体的关键词。", systemImage: "magnifyingglass")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            case .failed(let message):
                Label(message, systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }

        if placeSearchViewModel.isResolvingSelection {
            ProgressView("读取地点详情...")
        }

        if let selectionErrorMessage = placeSearchViewModel.selectionErrorMessage {
            Label(selectionErrorMessage, systemImage: "exclamationmark.triangle")
                .font(.footnote)
                .foregroundStyle(.red)
        }
    }

    private var mapLinkImportDisclosure: some View {
        DisclosureGroup(isExpanded: $isShowingMapLinkImport) {
            TextField("粘贴 Apple Maps 或 Google Maps 链接", text: $mapLinkText, axis: .vertical)
                .lineLimit(1...3)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focusedField, equals: .mapLink)

            HStack(spacing: AppTheme.Spacing.small) {
                Button {
                    pasteMapLinkFromClipboard()
                } label: {
                    Label("读取剪贴板", systemImage: "doc.on.clipboard")
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("读取剪贴板中的地图链接")

                Button {
                    importMapLink(mapLinkText)
                } label: {
                    if isImportingMapLink {
                        ProgressView()
                    } else {
                        Label("导入", systemImage: "square.and.arrow.down")
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isImportingMapLink || mapLinkText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityLabel("导入地图链接")
            }

            if let mapLinkImportError {
                Label(mapLinkImportError, systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        } label: {
            HStack(spacing: AppTheme.Spacing.small) {
                Image(systemName: "link")
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: AppTheme.Spacing.xxSmall) {
                    Text("粘贴地图链接导入")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)

                    Text("支持 Apple Maps / Google Maps")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var selectedPlaceSummary: PlaceSearchSelection? {
        guard
            let latitude = parsedLatitude,
            let longitude = parsedLongitude,
            (-90...90).contains(latitude),
            (-180...180).contains(longitude)
        else {
            return selectedSearchPlace
        }

        return PlaceSearchSelection(
            name: trimmedName.isEmpty ? selectedSearchPlace?.name ?? "地点" : trimmedName,
            address: trimmedAddress.isEmpty ? selectedSearchPlace?.address ?? "" : trimmedAddress,
            latitude: latitude,
            longitude: longitude,
            sourceURL: trimmedSourceURL,
            sourceProvider: sourceProviderForSave ?? selectedSearchPlace?.sourceProvider ?? "手动",
            coordinateSource: coordinateSourceForSave ?? selectedSearchPlace?.coordinateSource
        )
    }

    private func selectedPlaceSummarySection(_ selection: PlaceSearchSelection) -> some View {
        Section("已选择地点") {
            PlaceSearchSummaryCard(selection: selection)
        }
    }

    private var placeNameSection: some View {
        Section("地点名称") {
            TextField("名称", text: $name)
                .textInputAutocapitalization(.words)
                .focused($focusedField, equals: .name)
                .submitLabel(.done)
                .onSubmit { focusedField = nil }

            if let missingNameMessage {
                Label(missingNameMessage, systemImage: "exclamationmark.circle")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if let nonMappedPlaceHint {
                Label(nonMappedPlaceHint, systemImage: "location.slash")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var categorySection: some View {
        Section("分类") {
            PlaceCategoryGrid(selectedCategory: $category)
        }
    }

    private var visitTimeSection: some View {
        Section("访问时间") {
            Toggle("设置访问时间", isOn: $hasVisitDate)

            if hasVisitDate {
                DatePicker("计划访问", selection: $visitDate)
            }
        }
    }

    private var notesSection: some View {
        Section("备注") {
            TextField("备注", text: $notes, axis: .vertical)
                .lineLimit(2...5)
                .focused($focusedField, equals: .notes)
        }
    }

    private var advancedOptionsSection: some View {
        Section {
            DisclosureGroup(isExpanded: $isShowingAdvancedOptions) {
                TextField("手动地址", text: $address, axis: .vertical)
                    .lineLimit(1...3)
                    .focused($focusedField, equals: .address)

                TextField("纬度", text: $latitudeText)
                    .keyboardType(.numbersAndPunctuation)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focusedField, equals: .latitude)

                TextField("经度", text: $longitudeText)
                    .keyboardType(.numbersAndPunctuation)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focusedField, equals: .longitude)

                TextField("原始地图链接", text: $sourceURL, axis: .vertical)
                    .lineLimit(1...3)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focusedField, equals: .sourceURL)
            } label: {
                Label("高级选项", systemImage: "slider.horizontal.3")
            }
        } footer: {
            Text("通常不需要手动填写；搜索或导入地图链接后会自动保存地址和坐标。如果填写其中一个坐标，另一个也必须填写。")
        }
    }

    @ViewBuilder
    private var feedbackSection: some View {
        let messages = nonNameValidationMessages
        if !messages.isEmpty || saveError != nil {
            Section {
                ForEach(messages, id: \.self) { message in
                    Label(message, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                }

                if let saveError {
                    Label(saveError, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                }
            }
        }
    }

    private var validationMessages: [String] {
        var messages: [String] = []

        if let missingNameMessage {
            messages.append(missingNameMessage)
        }

        let hasLatitude = !trimmedLatitudeText.isEmpty
        let hasLongitude = !trimmedLongitudeText.isEmpty

        if hasLatitude != hasLongitude {
            messages.append("纬度和经度需要同时填写。")
            return messages
        }

        if hasLatitude, parsedLatitude == nil {
            messages.append("纬度请输入有效数字。")
        } else if let parsedLatitude, !(-90...90).contains(parsedLatitude) {
            messages.append("纬度范围必须在 -90 到 90 之间。")
        }

        if hasLongitude, parsedLongitude == nil {
            messages.append("经度请输入有效数字。")
        } else if let parsedLongitude, !(-180...180).contains(parsedLongitude) {
            messages.append("经度范围必须在 -180 到 180 之间。")
        }

        return messages
    }

    private var nonNameValidationMessages: [String] {
        var messages = validationMessages
        if let missingNameMessage {
            messages.removeAll { $0 == missingNameMessage }
        }
        return messages
    }

    private var missingNameMessage: String? {
        trimmedName.isEmpty ? "缺少地点名称：请搜索、导入地图链接，或手动填写名称。" : nil
    }

    private var nonMappedPlaceHint: String? {
        guard !trimmedName.isEmpty else {
            return nil
        }

        guard trimmedLatitudeText.isEmpty, trimmedLongitudeText.isEmpty else {
            return nil
        }

        return "此地点可以保存，但没有坐标，不会显示在地图页。"
    }

    private var canSave: Bool {
        validationMessages.isEmpty
    }

    private var saveAccessibilityHint: String {
        validationMessages.first ?? "保存当前地点"
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedAddress: String {
        address.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedNotes: String {
        notes.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedSourceURL: String? {
        sourceURL.trimmedNonEmpty
    }

    private var trimmedSourceProvider: String? {
        sourceProvider.trimmedNonEmpty
    }

    private var trimmedCoordinateSource: String? {
        coordinateSource.trimmedNonEmpty
    }

    private var trimmedLatitudeText: String {
        latitudeText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedLongitudeText: String {
        longitudeText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var parsedLatitude: Double? {
        parseCoordinate(trimmedLatitudeText)
    }

    private var parsedLongitude: Double? {
        parseCoordinate(trimmedLongitudeText)
    }

    private var hasValidParsedCoordinate: Bool {
        guard let parsedLatitude, let parsedLongitude else {
            return false
        }

        return (-90...90).contains(parsedLatitude) && (-180...180).contains(parsedLongitude)
    }

    private var selectedVisitDate: Date? {
        hasVisitDate ? visitDate : nil
    }

    private var sourceProviderForSave: String? {
        if let trimmedSourceProvider {
            return trimmedSourceProvider
        }

        if let inferredProvider = Self.sourceProvider(from: trimmedSourceURL) {
            return inferredProvider
        }

        return trimmedName.isEmpty ? nil : "手动"
    }

    private var coordinateSourceForSave: String? {
        if let trimmedCoordinateSource {
            return trimmedCoordinateSource
        }

        guard hasValidParsedCoordinate else {
            return nil
        }

        switch sourceProviderForSave {
        case "搜索":
            return "MapKit search"
        case "Apple Maps", "Google Maps":
            return "Map link"
        default:
            return "Manual"
        }
    }

    private func handleSearchTextChange(_ newValue: String) {
        let trimmedQuery = newValue.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmedQuery.isEmpty else {
            isShowingSearchSuggestions = false
            placeSearchViewModel.clearSuggestions()
            return
        }

        selectedSearchPlace = nil
        isShowingSearchSuggestions = true
        placeSearchViewModel.updateQuery(trimmedQuery)
    }

    private func selectSearchSuggestion(_ suggestion: PlaceSearchSuggestion) {
        focusedField = nil

        Task {
            guard let selection = await placeSearchViewModel.resolve(suggestion) else {
                return
            }

            applyPlaceSelection(selection)
        }
    }

    private func pasteMapLinkFromClipboard() {
        guard let pastedText = UIPasteboard.general.string?.trimmedNonEmpty else {
            mapLinkImportError = "剪贴板里没有可用的地图链接。"
            return
        }

        isShowingMapLinkImport = true
        mapLinkText = pastedText
        importMapLink(pastedText)
    }

    private func importMapLink(_ text: String) {
        let linkText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !linkText.isEmpty else {
            mapLinkImportError = "请先粘贴地图链接。"
            return
        }

        focusedField = nil
        isImportingMapLink = true
        mapLinkImportError = nil

        Task {
            do {
                let selection = try await MapLinkParser.importPlace(from: linkText)
                await MainActor.run {
                    applyPlaceSelection(selection)
                    mapLinkText = linkText
                    sourceURL = linkText
                    isImportingMapLink = false
                }
            } catch {
                await MainActor.run {
                    mapLinkImportError = (error as? LocalizedError)?.errorDescription
                        ?? "无法识别该地图链接，请尝试搜索地点名称或手动输入地址。"
                    isImportingMapLink = false
                }
            }
        }
    }

    private func applyPlaceSelection(_ selection: PlaceSearchSelection) {
        selectedSearchPlace = selection
        name = selection.name
        address = selection.address
        latitudeText = Self.coordinateText(from: selection.latitude)
        longitudeText = Self.coordinateText(from: selection.longitude)
        sourceURL = selection.sourceURL ?? ""
        sourceProvider = selection.sourceProvider ?? ""
        coordinateSource = selection.coordinateSource ?? ""
        isShowingSearchSuggestions = false
        placeSearchViewModel.clearSuggestions()
        searchText = ""
    }

    private func save() {
        guard canSave else { return }

        let now = Date()

        switch mode {
        case .create(let trip):
            let place = TripPlace(
                name: trimmedName,
                category: category,
                address: trimmedAddress,
                latitude: parsedLatitude,
                longitude: parsedLongitude,
                visitDate: selectedVisitDate,
                notes: trimmedNotes,
                sourceURL: trimmedSourceURL,
                sourceProvider: sourceProviderForSave,
                coordinateSource: coordinateSourceForSave,
                createdAt: now,
                updatedAt: now
            )
            modelContext.insert(place)
            trip.places.append(place)
            trip.updatedAt = now
        case .edit(let place):
            place.name = trimmedName
            place.category = category
            place.address = trimmedAddress
            place.latitude = parsedLatitude
            place.longitude = parsedLongitude
            place.visitDate = selectedVisitDate
            place.notes = trimmedNotes
            place.sourceURL = trimmedSourceURL
            place.sourceProvider = sourceProviderForSave
            place.coordinateSource = coordinateSourceForSave
            place.updatedAt = now
        }

        do {
            try modelContext.save()
            dismiss()
        } catch {
            saveError = "保存失败，请稍后重试。"
        }
    }

    private func parseCoordinate(_ text: String) -> Double? {
        guard !text.isEmpty else { return nil }

        let normalized = text.replacingOccurrences(of: ",", with: ".")
        return Double(normalized)
    }

    private static func coordinateText(from value: Double?) -> String {
        guard let value else { return "" }
        return "\(value)"
    }

    private static func sourceProvider(from urlText: String?) -> String? {
        guard let lowercasedURLText = urlText?.lowercased() else {
            return nil
        }

        if lowercasedURLText.contains("maps.apple.com") {
            return "Apple Maps"
        }

        if lowercasedURLText.contains("google.")
            || lowercasedURLText.contains("maps.app.goo.gl")
            || lowercasedURLText.contains("goo.gl/maps") {
            return "Google Maps"
        }

        return nil
    }

    private static func searchSelection(from place: TripPlace) -> PlaceSearchSelection? {
        guard let coordinate = place.validCoordinate else {
            return nil
        }

        return PlaceSearchSelection(
            name: place.name,
            address: place.address,
            latitude: coordinate.latitude,
            longitude: coordinate.longitude,
            sourceURL: place.sourceURL,
            sourceProvider: place.sourceProvider,
            coordinateSource: place.coordinateSource
        )
    }
}

private enum Field: Hashable {
    case search
    case mapLink
    case name
    case address
    case latitude
    case longitude
    case sourceURL
    case notes
}

private struct PlaceSearchSuggestionRow: View {
    let suggestion: PlaceSearchSuggestion

    var body: some View {
        HStack(alignment: .top, spacing: AppTheme.Spacing.small) {
            Image(systemName: "mappin.and.ellipse")
                .font(.system(size: AppTheme.IconSize.medium, weight: .semibold))
                .foregroundStyle(.tint)
                .frame(width: AppTheme.IconSize.large, height: AppTheme.IconSize.large)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: AppTheme.Spacing.xxSmall) {
                Text(suggestion.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)

                if !suggestion.subtitle.isEmpty {
                    Text(suggestion.subtitle)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
        }
        .padding(.vertical, AppTheme.Spacing.xxSmall)
        .contentShape(Rectangle())
    }
}

private struct PlaceCategoryGrid: View {
    @Binding var selectedCategory: TripPlaceCategory

    private static let columns = Array(
        repeating: GridItem(.flexible(minimum: 0), spacing: AppTheme.Spacing.xxSmall),
        count: 3
    )

    private var categories: [TripPlaceCategory] {
        TripPlaceCategory.allCases.sorted { lhs, rhs in
            lhs.sortOrder < rhs.sortOrder
        }
    }

    var body: some View {
        LazyVGrid(columns: Self.columns, spacing: AppTheme.Spacing.xxSmall) {
            ForEach(categories) { category in
                PlaceCategoryChip(
                    category: category,
                    isSelected: category == selectedCategory
                ) {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        selectedCategory = category
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
    }
}

private struct PlaceCategoryChip: View {
    let category: TripPlaceCategory
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                VStack(spacing: AppTheme.Spacing.xxSmall) {
                    Image(systemName: category.iconName)
                        .font(.system(size: AppTheme.IconSize.small, weight: .semibold))
                        .foregroundStyle(isSelected ? Color.accentColor : AppTheme.Colors.secondaryText)
                        .frame(height: AppTheme.IconSize.medium)
                        .accessibilityHidden(true)

                    Text(category.displayName)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isSelected ? Color.accentColor : .primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, minHeight: 52, maxHeight: 58)

                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: AppTheme.IconSize.small, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .padding(AppTheme.Spacing.xxSmall)
                        .accessibilityHidden(true)
                }
            }
            .background(chipBackground)
            .overlay {
                RoundedRectangle(cornerRadius: AppTheme.Radius.small, style: .continuous)
                    .stroke(
                        isSelected ? Color.accentColor : AppTheme.Colors.border,
                        lineWidth: isSelected ? 1.5 : 0.5
                    )
            }
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.Radius.small, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: AppTheme.Radius.small, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(category.displayName)
        .accessibilityValue(isSelected ? "已选择" : "未选择")
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private var chipBackground: Color {
        isSelected ? Color.accentColor.opacity(0.14) : AppTheme.Colors.elevatedBackground
    }
}

private struct PlaceSearchSummaryCard: View {
    let selection: PlaceSearchSelection

    var body: some View {
        HStack(alignment: .top, spacing: AppTheme.Spacing.small) {
            Image(systemName: "mappin.circle.fill")
                .font(.system(size: AppTheme.IconSize.medium, weight: .semibold))
                .foregroundStyle(.tint)
                .frame(width: AppTheme.IconSize.large, height: AppTheme.IconSize.large)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: AppTheme.Spacing.xxSmall) {
                Text(selection.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)

                Text(addressText)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)

                Label(sourceText, systemImage: sourceIconName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.top, AppTheme.Spacing.xxSmall)
            }
        }
        .padding(.vertical, AppTheme.Spacing.xxSmall)
    }

    private var addressText: String {
        selection.address.isEmpty ? "未填写地址" : selection.address
    }

    private var sourceText: String {
        "来源：\(selection.sourceProvider?.trimmedNonEmpty ?? "手动")"
    }

    private var sourceIconName: String {
        switch selection.sourceProvider?.trimmedNonEmpty {
        case "Apple Maps", "Google Maps":
            "link"
        case "搜索":
            "magnifyingglass"
        default:
            "hand.tap"
        }
    }
}

#Preview("Create") {
    NavigationStack {
        PlaceFormView(mode: .create(TripModulePreviewData.trip))
    }
    .modelContainer(TripModulePreviewData.container)
}

#Preview("Edit") {
    NavigationStack {
        PlaceFormView(mode: .edit(TripModulePreviewData.trip.places[0]))
    }
    .modelContainer(TripModulePreviewData.container)
}
