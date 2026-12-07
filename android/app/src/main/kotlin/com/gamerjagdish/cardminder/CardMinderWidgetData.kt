package com.gamerjagdish.cardminder

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate
import java.time.temporal.ChronoUnit

/**
 * A single widget row with its days-remaining value computed *at render time*
 * from the stored deactivation deadline, so the widget stays correct even if
 * the Flutter app has not been opened for days.
 */
data class WidgetCardItem(
    val json: JSONObject,
    val id: String,
    val name: String,
    val days: Int,
    val status: String,
)

object CardMinderWidgetData {
    const val PREFS_NAME = "HomeWidgetPreferences"

    fun load(context: Context): List<WidgetCardItem> {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val jsonString = prefs.getString("widget_cards_json", null)
        if (jsonString.isNullOrEmpty()) return emptyList()

        val today = LocalDate.now()
        val items = mutableListOf<WidgetCardItem>()
        try {
            val jsonArray = JSONArray(jsonString)
            for (i in 0 until jsonArray.length()) {
                val obj = jsonArray.optJSONObject(i) ?: continue
                val period = obj.optInt("period", 365)
                val days = computeDaysRemaining(obj, today)
                items.add(
                    WidgetCardItem(
                        json = obj,
                        id = obj.optString("id", ""),
                        name = obj.optString("name", "Card"),
                        days = days,
                        status = computeStatus(days, period, obj),
                    )
                )
            }
        } catch (e: Exception) {
            e.printStackTrace()
            return emptyList()
        }

        // Filter (mirrors the Flutter widget settings), evaluated against today's values
        val filter = prefs.getString("widget_filter", null) ?: "all"
        val filtered = items.filter {
            when (filter) {
                "action_needed" -> it.days <= 30
                "warning_and_urgent" -> it.days <= 90
                else -> true
            }
        }

        // Sort by urgency (fewest days remaining first), then tie-break by name
        val sorted = filtered.sortedWith(compareBy({ it.days }, { it.name.lowercase() }))

        val maxCards = prefs.getInt("widget_max_cards", Int.MAX_VALUE).coerceAtLeast(1)
        return if (sorted.size > maxCards) sorted.subList(0, maxCards) else sorted
    }

    /**
     * Calendar-day difference between today and the stored deadline (yyyy-MM-dd).
     * Falls back to the legacy precomputed "days" value for data written by older
     * app versions that did not store a deadline yet.
     */
    private fun computeDaysRemaining(obj: JSONObject, today: LocalDate): Int {
        val deadline = obj.optString("deadline", "")
        if (deadline.isNotEmpty()) {
            try {
                return ChronoUnit.DAYS.between(today, LocalDate.parse(deadline)).toInt()
            } catch (_: Exception) {
                // fall through to legacy value
            }
        }
        return obj.optInt("days", 0)
    }

    /** Mirrors CreditCard.status in lib/models/credit_card.dart. */
    private fun computeStatus(days: Int, period: Int, obj: JSONObject): String {
        if (!obj.has("deadline")) {
            // Legacy data: no period info to derive thresholds from
            return obj.optString("status", "SAFE")
        }
        if (days <= 0) return "EXPIRED"
        val critical = Math.round(period * 0.1).toInt().coerceIn(7, 30)
        val warning = Math.round(period * 0.25).toInt().coerceIn(15, 90)
        return when {
            days <= critical -> "URGENT"
            days <= warning -> "WARNING"
            else -> "SAFE"
        }
    }
}
