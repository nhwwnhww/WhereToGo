import MapKit
import SwiftUI

struct PlaceDetailView: View {
    @State private var isShowingEditForm = false

    let place: TripPlace

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.medium) {
                headerCard
                detailsCard

                if let coordinate {
                    mapCard(coordinate: coordinate)
                    navigationButton(coordinate: coordinate)
                }
            }
            .padding(AppTheme.Spacing.medium)
        }
        .navigationTitle(place.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("编辑") {
                    isShowingEditForm = true
                }
                .accessibilityLabel("编辑地点")
            }
        }
        .sheet(isPresented: $isShowingEditForm) {
            NavigationStack {
                PlaceFormView(mode: .edit(place))
            }
        }
        .background(AppTheme.Colors.screenBackground)
    }

    private var headerCard: some View {
        CardContainer {
            HStack(alignment: .top, spacing: AppTheme.Spacing.medium) {
                Image(systemName: "mappin.circle.fill")
                    .font(.system(size: AppTheme.IconSize.large))
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: AppTheme.Spacing.xSmall) {
                    Text(place.name)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(place.category.displayName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.tint)
                }

                Spacer(minLength: AppTheme.Spacing.small)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(place.name), 分类 \(place.category.displayName)")
    }

    private var detailsCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.medium) {
                SectionHeaderView(title: "地点信息")

                PlaceDetailRow(
                    title: "地址",
                    value: addressText,
                    systemImage: "location"
                )

                PlaceDetailRow(
                    title: "访问时间",
                    value: visitDateText,
                    systemImage: "calendar"
                )

                PlaceDetailRow(
                    title: "坐标",
                    value: coordinateText,
                    systemImage: "scope"
                )

                VStack(alignment: .leading, spacing: AppTheme.Spacing.xSmall) {
                    Label("备注", systemImage: "note.text")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)

                    Text(notesText)
                        .font(.body)
                        .foregroundStyle(place.notes.isEmpty ? AppTheme.Colors.secondaryText : .primary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func mapCard(coordinate: CLLocationCoordinate2D) -> some View {
        CardContainer {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.small) {
                SectionHeaderView(title: "地图")

                Map(position: .constant(.region(mapRegion(for: coordinate)))) {
                    Marker(mapItemName, coordinate: coordinate)
                }
                .frame(height: 180)
                .clipShape(RoundedRectangle(cornerRadius: AppTheme.Radius.medium, style: .continuous))
                .accessibilityLabel("地图，中心为 \(mapItemName)")
            }
        }
    }

    private func navigationButton(coordinate: CLLocationCoordinate2D) -> some View {
        PrimaryActionButton(
            "打开导航",
            systemImage: "arrow.triangle.turn.up.right.diamond",
            accessibilityLabel: "打开 Apple Maps 导航到 \(mapItemName)"
        ) {
            openInAppleMaps(coordinate: coordinate)
        }
    }

    private var coordinate: CLLocationCoordinate2D? {
        place.validCoordinate
    }

    private var addressText: String {
        place.address.isEmpty ? "未填写地址" : place.address
    }

    private var visitDateText: String {
        if let visitDate = place.visitDate {
            AppTheme.DateFormats.string(visitDate, format: AppTheme.DateFormats.dateTime)
        } else {
            "未安排访问时间"
        }
    }

    private var notesText: String {
        place.notes.isEmpty ? "未填写备注" : place.notes
    }

    private var coordinateText: String {
        guard let coordinate else {
            return "未设置坐标"
        }

        return String(format: "%.6f, %.6f", coordinate.latitude, coordinate.longitude)
    }

    private var mapItemName: String {
        place.name.isEmpty ? "地点" : place.name
    }

    private func mapRegion(for coordinate: CLLocationCoordinate2D) -> MKCoordinateRegion {
        MKCoordinateRegion(
            center: coordinate,
            latitudinalMeters: 800,
            longitudinalMeters: 800
        )
    }

    private func openInAppleMaps(coordinate: CLLocationCoordinate2D) {
        let placemark = MKPlacemark(coordinate: coordinate)
        let mapItem = MKMapItem(placemark: placemark)
        mapItem.name = place.name.isEmpty ? nil : place.name
        mapItem.openInMaps(
            launchOptions: [
                MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving
            ]
        )
    }
}

private struct PlaceDetailRow: View {
    let title: String
    let value: String
    let systemImage: String

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.xxSmall) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                Text(value)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } icon: {
            Image(systemName: systemImage)
                .foregroundStyle(.secondary)
                .frame(width: AppTheme.IconSize.medium, height: AppTheme.IconSize.medium)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    NavigationStack {
        PlaceDetailView(place: TripModulePreviewData.trip.places[0])
    }
    .modelContainer(TripModulePreviewData.container)
}
