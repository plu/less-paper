import Components
import Dependencies
import DependenciesMacros
import Foundation

@DependencyClient
struct PhotosCombinePresenter: Sendable {

    // True for one document holding every photo as a page, false for a document per photo.
    var present: @Sendable (_ photoCount: Int) async -> Bool = { _ in false }
}

extension PhotosCombinePresenter: TestDependencyKey {

    static let previewValue = Self(
        present: { _ in false }
    )

    static let testValue = Self()
}

extension PhotosCombinePresenter: DependencyKey {

    static let liveValue = Self(
        present: present(photoCount:)
    )
}

private extension PhotosCombinePresenter {

    static func present(photoCount: Int) async -> Bool {
        @Dependency(\.popupPresenter)
        var popupPresenter

        // Asked after the picker rather than inside it, because the system photo picker takes no
        // controls of its own. Neither answer loses anything, so the popup's cancel is simply the
        // second choice.
        return await popupPresenter.present { resolve in
            ConfirmationPopupView(
                title: .photosCombineTitle,
                message: .photosCombineMessage(photoCount),
                confirmTitle: .photosCombineConfirm,
                cancelTitle: .photosCombineCancel,
                cancel: { resolve(false) },
                confirm: { resolve(true) }
            )
        } ?? false
    }
}

extension DependencyValues {

    var photosCombine: PhotosCombinePresenter {
        get { self[PhotosCombinePresenter.self] }
        set { self[PhotosCombinePresenter.self] = newValue }
    }
}
