//
//  BottomBar.swift
//  Bridgekit
//
//  The navigation controller's toolbar, shared by what bridgekit draws in
//  it: toolbar's buttons and a search placed in the toolbar. It shows while
//  the screen on top has either, so neither hides it from under the other.
//

import UIKit

@MainActor
extension UIViewController {
    /// Whether this screen has something in the bottom toolbar.
    var usesBottomBar: Bool {
        toolbarItems?.isEmpty == false
    }

    /// The toolbar's items other than the search.
    var bottomBarButtons: [UIBarButtonItem] {
        (toolbarItems ?? []).filter { item in
            if #available(iOS 26.0, *), item === navigationItem.searchBarPlacementBarButtonItem { return false }
            return item.tag != Self.searchSpaceTag
        }
    }

    /// Puts `buttons` in the toolbar, and after them the screen's search if
    /// that is placed there. UIKit draws an integrated search in the
    /// navigation bar unless its item is among the toolbar's.
    func setBottomBarButtons(_ buttons: [UIBarButtonItem], animated: Bool) {
        var items = buttons
        if #available(iOS 26.0, *), searchesInBottomBar {
            // A primary button already sits at the end, after a flexible
            // space; a fixed one keeps the search out of its glass.
            let space: UIBarButtonItem = buttons.contains { $0.tag == Self.primarySpaceTag } ? .fixedSpace(0) : .flexibleSpace()
            space.tag = Self.searchSpaceTag
            items += [space, navigationItem.searchBarPlacementBarButtonItem]
        }
        setToolbarItems(items.isEmpty ? nil : items, animated: animated)
        updateBottomBar()
    }

    /// The space before toolbar's primary button.
    static let primarySpaceTag = 0x5EA2C3
    private static let searchSpaceTag = 0x5EA2C4

    private var searchesInBottomBar: Bool {
        guard #available(iOS 26.0, *) else { return false }
        return navigationItem.searchController != nil && navigationItem.preferredSearchBarPlacement == .integratedButton
    }

    /// Shows or hides the toolbar for this screen, only while it is the one
    /// on top: the toolbar is shared by every screen in the stack.
    func updateBottomBar() {
        guard let navigationController, navigationController.topViewController === self else { return }
        if navigationController.isToolbarHidden == usesBottomBar {
            navigationController.setToolbarHidden(!usesBottomBar, animated: true)
        }
    }

    /// This screen is going. Not through updateBottomBar: on a push or a pop
    /// UIKit has already changed the stack, so this screen is no longer the
    /// top one. A screen arriving with something of its own in the toolbar
    /// (popped back to, its page already connected) keeps it; any other shows
    /// it again when its page connects.
    func leaveBottomBar() {
        guard usesBottomBar, let navigationController, !navigationController.isToolbarHidden,
              navigationController.topViewController?.usesBottomBar != true else { return }
        navigationController.setToolbarHidden(true, animated: true)
    }
}
