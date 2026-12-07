package com.gamerjagdish.cardminder

import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.view.View
import android.widget.RemoteViews
import androidx.core.widget.RemoteViewsCompat

/** Builds the scrollable card rows shown in the home screen widget. */
object CardMinderWidgetItems {

    /** One row per card, keyed by card id so the list keeps its position on refresh. */
    fun build(context: Context): RemoteViewsCompat.RemoteCollectionItems {
        // Days remaining, status and filtering are recomputed from the stored
        // deadlines on every refresh, so the list never shows stale counters.
        val cards = CardMinderWidgetData.load(context)
        val builder = RemoteViewsCompat.RemoteCollectionItems.Builder()
            .setHasStableIds(true)
            .setViewTypeCount(1)
        cards.forEachIndexed { position, card ->
            val isLast = position == cards.size - 1
            builder.addItem(itemId(card, position), rowViews(context, card, isLast))
        }
        return builder.build()
    }

    private fun itemId(card: WidgetCardItem, position: Int): Long =
        if (card.id.isNotEmpty()) card.id.hashCode().toLong() else position.toLong()

    private fun rowViews(context: Context, card: WidgetCardItem, isLast: Boolean): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.card_minder_widget_item)
        try {
            val item = card.json
            val id = card.id
            val name = card.name
            val digits = item.optString("digits", "0000")
            val colorHex = item.optString("color", DEFAULT_CARD_COLOR)
            val network = item.optString("network", "Card")
            val days = card.days
            val status = card.status
            views.setTextViewText(R.id.widget_name, name)
            // Show only the card network under the card name (no redundant card number)
            views.setTextViewText(R.id.widget_subtitle, network)

            bindMiniCard(views, digits, colorHex)

            // Days Remaining Text
            views.setTextViewText(R.id.widget_days, "${days.coerceAtLeast(0)}d")

            // Urgency Status Pill (High-contrast text colors following device theme)
            val (pillRes, pillTextColorRes, statusLabel) = getUrgencyStyle(status, days)
            views.setTextViewText(R.id.widget_status, statusLabel)
            views.setInt(R.id.widget_status, "setBackgroundResource", pillRes)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                views.setColor(R.id.widget_status, "setTextColor", pillTextColorRes)
                views.setColor(R.id.widget_days, "setTextColor", pillTextColorRes)
            } else {
                val color = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    context.getColor(pillTextColorRes)
                } else {
                    @Suppress("DEPRECATION")
                    context.resources.getColor(pillTextColorRes)
                }
                views.setTextColor(R.id.widget_status, color)
                views.setTextColor(R.id.widget_days, color)
            }

            // Hide hairline divider under the last card item in the list
            views.setViewVisibility(
                R.id.widget_item_divider,
                if (isLast) View.GONE else View.VISIBLE
            )

            // Fill-in Intent to trigger the widget's PendingIntentTemplate with card deep-link
            val fillInIntent = Intent().apply {
                action = "es.antonborri.home_widget.action.LAUNCH"
                val uri = if (id.isNotEmpty()) {
                    Uri.parse("cardminder://card?id=$id")
                } else {
                    Uri.parse("cardminder://card?name=${Uri.encode(name)}&digits=$digits")
                }
                data = uri
                putExtra("card_id", id)
                putExtra("card_name", name)
                putExtra("card_digits", digits)
            }
            views.setOnClickFillInIntent(R.id.widget_item_container, fillInIntent)
            views.setOnClickFillInIntent(R.id.widget_card_image, fillInIntent)
            views.setOnClickFillInIntent(R.id.widget_text_container, fillInIntent)
            views.setOnClickFillInIntent(R.id.widget_name, fillInIntent)
            views.setOnClickFillInIntent(R.id.widget_subtitle, fillInIntent)
            views.setOnClickFillInIntent(R.id.widget_status_container, fillInIntent)
            views.setOnClickFillInIntent(R.id.widget_days, fillInIntent)
            views.setOnClickFillInIntent(R.id.widget_status, fillInIntent)
        } catch (e: Exception) {
            e.printStackTrace()
        }
        return views
    }

    private fun getUrgencyStyle(status: String, days: Int): Triple<Int, Int, String> {
        return when {
            status.equals("EXPIRED", ignoreCase = true) || days <= 0 -> {
                Triple(R.drawable.widget_badge_expired, R.color.widget_status_expired_text, "EXPIRED")
            }
            status.equals("CRITICAL", ignoreCase = true) || status.equals("URGENT", ignoreCase = true) -> {
                Triple(R.drawable.widget_badge_critical, R.color.widget_status_critical_text, "URGENT")
            }
            status.equals("WARNING", ignoreCase = true) -> {
                Triple(R.drawable.widget_badge_warning, R.color.widget_status_warning_text, "WARNING")
            }
            else -> {
                Triple(R.drawable.widget_badge_safe, R.color.widget_status_safe_text, "SAFE")
            }
        }
    }

    /** Colors the mini card and writes the last 4 digits on it, like the app's card tiles. */
    private fun bindMiniCard(views: RemoteViews, digits: String, colorHex: String) {
        val cardColor = try {
            Color.parseColor(colorHex)
        } catch (_: IllegalArgumentException) {
            Color.parseColor(DEFAULT_CARD_COLOR)
        }
        views.setInt(R.id.widget_card_body, "setColorFilter", cardColor)

        // Dark text on light cards, matching the luminance check in the app theme.
        val luminance = (0.299 * Color.red(cardColor) +
            0.587 * Color.green(cardColor) +
            0.114 * Color.blue(cardColor)) / 255.0
        val textColor = if (luminance > 0.45) Color.parseColor("#0F172A") else Color.WHITE
        views.setTextColor(R.id.widget_card_digits, textColor)

        val lastFour = if (digits.length >= 4) digits.takeLast(4) else digits.padStart(4, '0')
        views.setTextViewText(R.id.widget_card_digits, lastFour)
    }

    private const val DEFAULT_CARD_COLOR = "#273B66"
}
