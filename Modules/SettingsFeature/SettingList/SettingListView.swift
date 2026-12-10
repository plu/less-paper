import ComposableArchitecture
import CorrespondentsFeature
import CustomFieldsFeature
import DesignTokens
import DiagnosticsFeature
import DocumentTypesFeature
import LicensesFeature
import PdfPasswordsFeature
import SavedViewsFeature
import ServersFeature
import ShareFeature
import StoragePathsFeature
import SwiftUI
import TagsFeature
import TipsFeature
import TrashFeature
import VisionKit

@ViewAction(for: SettingListReducer.self)
public struct SettingListView: View {

    public var body: some View {
        NavigationStack(path: $store.scope(state: \.path, action: \.path)) {
            List {
                // Its own section at the top rather than buried alphabetically among Diagnostics
                // and Licenses: the tip invitation sends people here once and never again, so the
                // row it lands them beside has to be the one they remember.
                Section {
                    NavigationLink(
                        state: SettingListReducer.Path.State.tipList(TipListReducer.State())
                    ) {
                        Label(.tips, systemImage: "cup.and.saucer")
                    }
                    .listRowBackground(Color.m3SurfaceContainer)
                }

                Section {
                    NavigationLink(
                        state: SettingListReducer.Path.State.serverList(ServerListReducer.State())
                    ) {
                        Label(.servers, systemImage: "server.rack")
                    }
                    .listRowBackground(Color.m3SurfaceContainer)
                } header: {
                    Text(.sectionConnection)
                } footer: {
                    Text([store.server.username, store.server.alias].joined(separator: "@"))
                }

                // Everything the server owns, and nothing else: with PDF passwords moved out this
                // section is entirely permission-gated, so a restricted account loses the whole
                // thing rather than being left with one stray row under a header about the library.
                //
                // A-Z by English title, as every section here is. German sorts differently and is
                // left alone: reordering per locale would give the two languages different
                // screenshots for no reader's benefit.
                if store.canViewLibrary {
                    Section {
                        if store.canViewCorrespondents {
                            NavigationLink(
                                state: SettingListReducer.Path.State.correspondentList(CorrespondentListReducer.State(server: store.server))
                            ) {
                                Label(.correspondents, systemImage: "person")
                            }
                            .listRowBackground(Color.m3SurfaceContainer)
                        }

                        if store.canViewCustomFields {
                            NavigationLink(
                                state: SettingListReducer.Path.State.customFieldList(CustomFieldListReducer.State(server: store.server))
                            ) {
                                Label(.customFields, systemImage: "list.bullet.rectangle")
                            }
                            .listRowBackground(Color.m3SurfaceContainer)
                        }

                        if store.canViewDocumentTypes {
                            NavigationLink(
                                state: SettingListReducer.Path.State.documentTypeList(DocumentTypeListReducer.State(server: store.server))
                            ) {
                                Label(.documentTypes, systemImage: "document.badge.gearshape")
                            }
                            .listRowBackground(Color.m3SurfaceContainer)
                        }

                        if store.canViewSavedViews {
                            NavigationLink(
                                state: SettingListReducer.Path.State.savedViewList(SavedViewListReducer.State(server: store.server))
                            ) {
                                Label(.savedViews, systemImage: "line.3.horizontal.decrease")
                            }
                            .listRowBackground(Color.m3SurfaceContainer)
                        }

                        if store.canViewStoragePaths {
                            NavigationLink(
                                state: SettingListReducer.Path.State.storagePathList(StoragePathListReducer.State(server: store.server))
                            ) {
                                Label(.storagePaths, systemImage: "folder")
                            }
                            .listRowBackground(Color.m3SurfaceContainer)
                        }

                        if store.canViewTags {
                            NavigationLink(
                                state: SettingListReducer.Path.State.tagList(TagListReducer.State(server: store.server))
                            ) {
                                Label(.tags, systemImage: "tag")
                            }
                            .listRowBackground(Color.m3SurfaceContainer)
                        }

                        if store.canViewTrash {
                            NavigationLink(
                                state: SettingListReducer.Path.State.trashList(TrashListReducer.State(server: store.server))
                            ) {
                                Label(.trash, systemImage: "trash")
                            }
                            .listRowBackground(Color.m3SurfaceContainer)
                        }
                    } header: {
                        Text(.sectionLibrary)
                    }
                }

                if store.canAddDocuments {
                    Section {
                        if store.canImport {
                            Button {
                                send(.importButtonTapped)
                            } label: {
                                Label {
                                    Text(.import)
                                        .foregroundStyle(Color.m3OnSurface)
                                } icon: {
                                    Image(systemName: "doc.badge.plus")
                                }
                            }
                            .listRowBackground(Color.m3SurfaceContainer)

                            Button {
                                send(.photosButtonTapped)
                            } label: {
                                Label {
                                    Text(.photos)
                                        .foregroundStyle(Color.m3OnSurface)
                                } icon: {
                                    Image(systemName: "photo.on.rectangle")
                                }
                            }
                            .listRowBackground(Color.m3SurfaceContainer)
                        }

                        if store.canScan {
                            Button {
                                send(.scanButtonTapped)
                            } label: {
                                Label {
                                    Text(.scan)
                                        .foregroundStyle(Color.m3OnSurface)
                                } icon: {
                                    Image(systemName: "camera")
                                }
                            }
                            .listRowBackground(Color.m3SurfaceContainer)
                        }
                    } header: {
                        Text(.sectionAddDocuments)
                    }
                }

                // Nothing in here reaches the server. Offline documents are files downloaded onto
                // this phone, PDF passwords live in its keychain, and the swipe actions are a
                // preference held for the app rather than per account - which is why PDF passwords
                // is no longer filed beside the server's own lists.
                Section {
                    NavigationLink(
                        state: SettingListReducer.Path.State.offlineSettings(OfflineSettingsReducer.State(server: store.server))
                    ) {
                        Label(.offline, systemImage: "arrow.down.circle")
                    }
                    .listRowBackground(Color.m3SurfaceContainer)

                    NavigationLink(
                        state: SettingListReducer.Path.State.pdfPasswordList(PdfPasswordListReducer.State())
                    ) {
                        Label(.pdfPasswords, systemImage: "key")
                    }
                    .listRowBackground(Color.m3SurfaceContainer)

                    NavigationLink(
                        state: SettingListReducer.Path.State.swipeActionSettings(SwipeActionSettingsReducer.State())
                    ) {
                        Label(.swipeActions, systemImage: "hand.draw")
                    }
                    .listRowBackground(Color.m3SurfaceContainer)
                } header: {
                    Text(.sectionThisDevice)
                }

                Section {
                    NavigationLink(
                        state: SettingListReducer.Path.State.diagnosticsList(DiagnosticsListReducer.State())
                    ) {
                        Label(.diagnostics, systemImage: "stethoscope")
                    }
                    .listRowBackground(Color.m3SurfaceContainer)

                    Link(destination: Self.repositoryUrl) {
                        Label {
                            Text(.github)
                                .foregroundStyle(Color.m3OnSurface)
                        } icon: {
                            Image(systemName: "chevron.left.forwardslash.chevron.right")
                        }
                    }
                    .listRowBackground(Color.m3SurfaceContainer)

                    NavigationLink(
                        state: SettingListReducer.Path.State.licenseList(LicenseListReducer.State())
                    ) {
                        Label(.licenses, systemImage: "rosette")
                    }
                    .listRowBackground(Color.m3SurfaceContainer)

                    Link(destination: Self.reviewUrl) {
                        Label {
                            Text(.rate)
                                .foregroundStyle(Color.m3OnSurface)
                        } icon: {
                            Image(systemName: "star")
                        }
                    }
                    .listRowBackground(Color.m3SurfaceContainer)
                } header: {
                    Text(.sectionAbout)
                } footer: {
                    HStack {
                        Spacer()
                        Text(store.appVersion)
                            .font(.caption)
                            .foregroundStyle(Color.m3OnSurfaceVariant)
                        Spacer()
                    }
                }

                // Compiled out entirely off the simulator, so it cannot reach a device build, a
                // TestFlight build or the App Store - not hidden at runtime, absent.
                #if DEBUG && targetEnvironment(simulator)
                Section {
                    NavigationLink(
                        state: SettingListReducer.Path.State.debugSettings(DebugSettingsReducer.State())
                    ) {
                        Label("Debug", systemImage: "ladybug")
                    }
                    .listRowBackground(Color.m3SurfaceContainer)
                }
                #endif
            }
            .background(Color.m3SurfaceContainerLowest)
            .navigationBarTitleDisplayMode(.inline)
            .navigationTitle(.settings)
            .scrollContentBackground(.hidden)
        } destination: { store in
            switch store.case {
            case let .correspondentList(store):
                CorrespondentListView(store: store)
            case let .customFieldList(store):
                CustomFieldListView(store: store)
            #if DEBUG && targetEnvironment(simulator)
            case let .debugSettings(store):
                DebugSettingsView(store: store)
            #endif
            case let .diagnosticsList(store):
                DiagnosticsListView(store: store)
            case let .documentTypeList(store):
                DocumentTypeListView(store: store)
            case let .offlineSettings(store):
                OfflineSettingsView(store: store)
            case let .license(license):
                LicenseView(license: license)
            case let .licenseList(store):
                LicenseListView(store: store)
            case let .pdfPasswordList(store):
                PdfPasswordListView(store: store)
            case let .savedViewList(store):
                SavedViewListView(store: store)
            case let .serverList(store):
                ServerListView(store: store)
            case let .storagePathList(store):
                StoragePathListView(store: store)
            case let .swipeActionSettings(store):
                SwipeActionSettingsView(store: store)
            case let .tagList(store):
                TagListView(store: store)
            case let .tipList(store):
                TipListView(store: store)
            case let .trashList(store):
                TrashListView(store: store)
            }
        }
        .documentImport(
            store: store.scope(state: \.documentImport, action: \.documentImport)
        )
    }

    public init(store: StoreOf<SettingListReducer>) {
        self.store = store
    }

    @Bindable
    public var store: StoreOf<SettingListReducer>

    // Opens the App Store rather than asking StoreKit for the review prompt. That prompt is
    // rate-limited and silent - iOS shows it at most three times a year and says nothing when it
    // declines - so a row that appears to do nothing is the ordinary outcome rather than the rare
    // one. It also shares its four-month cooldown with the ask that follows an import or a tip, and
    // tapping here must not spend that.
    //
    // `action=write-review` is what opens the review sheet; without it the link lands on the
    // description page.
    static let reviewUrl = URL(string: "https://apps.apple.com/app/id6464425056?action=write-review")!

    private static let repositoryUrl = URL(string: "https://github.com/plu/less-paper")!
}

#Preview {
    List {
        SettingListView(
            store: Store(
                initialState: SettingListReducer.State(server: .testValue()),
                reducer: {
                    SettingListReducer()
                }
            )
        )
    }
}
