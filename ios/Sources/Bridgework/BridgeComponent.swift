// Copied from joemasilotti/bridge-components (MIT, Copyright (c) 2025 Joseph Masilotti)
// at 444ca73. See THIRD_PARTY_NOTICES.md.

import HotwireNative
import UIKit

extension BridgeComponent {
    var viewController: UIViewController? {
        delegate?.destination as? UIViewController
    }
}
