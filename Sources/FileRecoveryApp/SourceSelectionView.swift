import AppKit
import SwiftUI

struct SourceSelectionView: View {
    @ObservedObject var viewModel: RecoveryViewModel
    let showHome: () -> Void

    @State private var selectedVolumeID: ExternalDevice.ID?
    @State private var showsAdvancedDevices = false

    private let columns = [GridItem(.adaptive(minimum: 300), spacing: 14)]

    private var volumes: [ExternalDevice] {
        viewModel.externalDevices
            .filter { !$0.isWholeDisk && !$0.isSystemPartition }
            .sorted {
                let order = $0.userFacingName.localizedStandardCompare($1.userFacingName)
                if order == .orderedSame {
                    return $0.identifier.localizedStandardCompare($1.identifier) == .orderedAscending
                }
                return order == .orderedAscending
            }
    }

    private var selectedVolume: ExternalDevice? {
        volumes.first { $0.id == selectedVolumeID }
    }

    private var advancedDevices: [ExternalDevice] {
        viewModel.externalDevices.filter(\.isWholeDisk).sorted {
            $0.identifier.localizedStandardCompare($1.identifier) == .orderedAscending
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header
                volumeSection

                if let warning = viewModel.logWarning {
                    NoticeBand(text: warning, systemImage: "clock.badge.exclamationmark", tint: .red)
                }

                Button(action: viewModel.chooseSource) {
                    Label("Open a disk image, file, or folder…", systemImage: "folder.badge.gearshape")
                }
                .buttonStyle(.bordered)
                .help("Disk images can contain deleted files. Folders contain existing files only.")

                if !advancedDevices.isEmpty {
                    advancedSection
                }
            }
            .frame(maxWidth: 1120, alignment: .leading)
            .padding(.horizontal, 36)
            .padding(.vertical, 32)
            .frame(maxWidth: .infinity)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !volumes.isEmpty {
                selectionBar
            }
        }
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button(action: showHome) {
                    Label("All Tools", systemImage: "chevron.backward")
                }
                .help("Back to the list of tools")
            }
            ToolbarItem(placement: .primaryAction) {
                Button(action: refreshDevices) {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .disabled(viewModel.isRefreshingDevices)
                .help("Look for newly connected drives")
            }
        }
        .onAppear {
            if viewModel.externalDevices.isEmpty {
                refreshDevices()
            }
        }
        .onChange(of: viewModel.externalDevices) { _, _ in
            selectedVolumeID = nil
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Choose a volume to scan")
                .font(.system(size: 32, weight: .bold))
                .accessibilityAddTraits(.isHeader)
            Text("Scan an external drive or memory card for deleted files.")
                .font(.title3)
                .foregroundStyle(.secondary)
        }
    }

    private var volumeSection: some View {
        let candidates = volumes
        let volumesByName = Dictionary(grouping: candidates, by: \.userFacingName)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Text("External drives")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if viewModel.isRefreshingDevices {
                    ProgressView().controlSize(.small)
                    Text("Looking for drives…")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }

            if candidates.isEmpty {
                if !viewModel.isRefreshingDevices {
                    noDrivesCard
                }
            } else {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 14) {
                    ForEach(candidates) { volume in
                        VolumeCard(
                            volume: volume,
                            isSelected: volume.id == selectedVolumeID,
                            showsIdentifier: (volumesByName[volume.userFacingName]?.count ?? 0) > 1
                        ) {
                            selectedVolumeID = volume.id
                        }
                    }
                }
                .disabled(viewModel.isRefreshingDevices)
            }
        }
    }

    private var selectionBar: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(selectedVolume?.userFacingName ?? "Select a volume")
                        .font(.headline)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Label("Read-only scanning", systemImage: "lock.shield")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    guard !viewModel.isRefreshingDevices, let volume = selectedVolume else { return }
                    viewModel.chooseDevice(volume)
                } label: {
                    Label("Continue to scan setup", systemImage: "arrow.right")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .disabled(selectedVolume == nil || viewModel.isRefreshingDevices)
            }
            .frame(maxWidth: 1120)
            .padding(.horizontal, 36)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity)
        }
        .background(.bar)
    }

    private func refreshDevices() {
        // BSD disk identifiers may be reused after a drive is unplugged.
        selectedVolumeID = nil
        viewModel.refreshDevices()
    }

    private var advancedSection: some View {
        DisclosureGroup(isExpanded: $showsAdvancedDevices) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Scan an entire disk if its volume is missing or its partition information is damaged. Results can include existing files.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                ForEach(advancedDevices) { device in
                    AdvancedDeviceButton(device: device) {
                        viewModel.chooseDevice(device)
                    }
                }
            }
            .padding(.top, 10)
        } label: {
            Label("Advanced whole-disk scans", systemImage: "externaldrive.badge.plus")
                .font(.callout.weight(.medium))
        }
        .disabled(viewModel.isRefreshingDevices)
    }

    private var noDrivesCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "externaldrive")
                .font(.system(size: 30))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(advancedDevices.isEmpty ? "No external drives found" : "No volumes found")
                .font(.headline)
            Text(advancedDevices.isEmpty
                 ? "Connect a drive or memory card, then refresh."
                 : "Open Advanced whole-disk scans below to choose an entire disk.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Refresh", action: refreshDevices)
        }
        .padding(26)
        .frame(maxWidth: .infinity)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 14))
    }
}

private struct VolumeCard: View {
    let volume: ExternalDevice
    let isSelected: Bool
    let showsIdentifier: Bool
    let select: () -> Void

    @State private var isHovering = false

    private var metadata: String {
        let capacity = ByteCountFormatter.string(fromByteCount: Int64(clamping: volume.size), countStyle: .file)
        var details = [volume.filesystemLabel, capacity]
        if let bus = volume.busProtocol { details.append(bus) }
        if showsIdentifier { details.append(volume.identifier) }
        return details.joined(separator: " · ")
    }

    private var compatibilityNote: String? {
        switch volume.recoveryCompatibility {
        case .fullySupported: nil
        case .limited: "Limited recovery"
        case .unknown: "Compatibility unknown"
        }
    }

    private var compatibilityHelp: String {
        switch volume.recoveryCompatibility {
        case .fullySupported:
            "The scan searches free space for deleted files and can recover original names where available."
        case .limited, .unknown:
            "The scan searches the whole volume, so results can include existing files."
        }
    }

    var body: some View {
        Button(action: select) {
            HStack(spacing: 12) {
                Image(systemName: "externaldrive.fill")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 42, height: 42)
                    .background(Color.accentColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    Text(volume.userFacingName)
                        .font(.headline)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(metadata)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let compatibilityNote {
                        Label(compatibilityNote, systemImage: "exclamationmark.circle")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)

                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Color.accentColor)
                    .opacity(isSelected ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 94, alignment: .leading)
            .background(
                isSelected ? Color.accentColor.opacity(0.12) : Color.primary.opacity(isHovering ? 0.075 : 0.045),
                in: RoundedRectangle(cornerRadius: 14)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(isSelected ? Color.accentColor : Color.primary.opacity(0.12), lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .accessibilityLabel([volume.userFacingName, metadata, compatibilityNote].compactMap { $0 }.joined(separator: ", "))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .help("\(volume.userFacingName) (\(volume.identifier)). \(compatibilityHelp)")
    }
}

private struct AdvancedDeviceButton: View {
    let device: ExternalDevice
    let action: () -> Void

    var body: some View {
        let capacity = ByteCountFormatter.string(fromByteCount: Int64(clamping: device.size), countStyle: .file)
        Button(action: action) {
            HStack(spacing: 10) {
                Label("Entire disk (\(device.identifier))", systemImage: "externaldrive.fill")
                    .font(.callout.weight(.medium))
                Text([capacity, device.busProtocol].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .padding(10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 9))
    }
}

private struct SourceSelectionViewPreviews: PreviewProvider {
    static var previews: some View {
        let viewModel = RecoveryViewModel(
            recoveryLogURL: URL(fileURLWithPath: "/tmp/file-recovery-preview/recovered.json"),
            reviewLogURL: URL(fileURLWithPath: "/tmp/file-recovery-preview/review.json")
        )
        viewModel.externalDevices = [
            ExternalDevice(
                identifier: "disk4s2",
                volumeName: nil,
                size: 1_000_204_886_016,
                isWholeDisk: false,
                contentType: "Apple_APFS",
                busProtocol: "USB",
                physicalName: "Photo Archive SSD"
            ),
            ExternalDevice(
                identifier: "disk5s1",
                volumeName: "Camera Card",
                size: 64_000_000_000,
                isWholeDisk: false,
                filesystemName: "ExFAT",
                busProtocol: "USB",
                physicalName: "Camera Card Reader"
            ),
            ExternalDevice(
                identifier: "disk5s2",
                volumeName: "Camera Card",
                size: 64_000_000_000,
                isWholeDisk: false,
                contentType: "Microsoft Basic Data",
                filesystemName: "ExFAT",
                busProtocol: "USB",
                physicalName: "Camera Card Reader"
            ),
            ExternalDevice(
                identifier: "disk4",
                volumeName: nil,
                size: 1_000_204_886_016,
                isWholeDisk: true,
                busProtocol: "USB",
                physicalName: "Photo Archive SSD"
            ),
            ExternalDevice(
                identifier: "disk5",
                volumeName: nil,
                size: 128_043_712_512,
                isWholeDisk: true,
                busProtocol: "USB",
                physicalName: "Camera Card Reader"
            )
        ]
        return SourceSelectionView(viewModel: viewModel, showHome: {})
            .frame(width: 1180, height: 760)
    }
}
