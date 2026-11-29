package dev.bridgekit

import android.widget.TextView
import androidx.appcompat.widget.Toolbar
import androidx.core.view.children

/**
 * The toolbar's own title view. Toolbar keeps it private, but it is a child
 * TextView showing the title, and the same instance for the toolbar's whole
 * life: Hotwire's later setTitle calls change its text, not the view, so a
 * click listener or a visibility set on it stays.
 */
internal object ToolbarTitle {
    fun find(toolbar: Toolbar): TextView? {
        val title = toolbar.title?.toString().orEmpty()
        if (title.isEmpty()) return null
        return toolbar.children.filterIsInstance<TextView>().firstOrNull { it.text?.toString() == title }
    }
}
