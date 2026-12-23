package dev.bridgekit

/**
 * Orders for the items bridgekit adds to the toolbar's menu. MenuBuilder
 * reads an order's top 16 bits as a category and throws "order does not
 * contain a valid category" for an unknown one, so Int.MIN_VALUE and
 * Int.MAX_VALUE can't be used to put an item first or last. These stay in
 * the low 16 bits (no category): search first, the page's nav buttons in
 * their own order after it, share last.
 */
internal object ToolbarOrder {
    private const val USER_MASK = 0x0000ffff

    const val SEARCH = 0
    const val SHARE = USER_MASK

    /** The nav button at [position] among the page's toolbar buttons. */
    fun navButton(position: Int) = (position + 1).coerceIn(SEARCH + 1, SHARE - 1)

    /** True when MenuBuilder accepts [order]: no category bits set. */
    fun isValid(order: Int) = order and USER_MASK.inv() == 0
}
