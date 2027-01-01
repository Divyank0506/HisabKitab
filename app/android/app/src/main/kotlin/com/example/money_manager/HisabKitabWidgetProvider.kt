package com.example.money_manager

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider

class HisabKitabWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences
    ) {
        appWidgetIds.forEach { widgetId ->
            val views = RemoteViews(context.packageName, R.layout.hisabkitab_widget).apply {
                setTextViewText(
                    R.id.tv_net_worth,
                    widgetData.getString("net_worth", "₹0.00") ?: "₹0.00"
                )
                setTextViewText(
                    R.id.tv_cash_bank,
                    widgetData.getString("cash_bank", "₹0.00") ?: "₹0.00"
                )
                setTextViewText(
                    R.id.tv_month_income,
                    widgetData.getString("month_income", "₹0.00") ?: "₹0.00"
                )
                setTextViewText(
                    R.id.tv_month_expense,
                    widgetData.getString("month_expense", "₹0.00") ?: "₹0.00"
                )
                setTextViewText(
                    R.id.tv_updated_at,
                    widgetData.getString("updated_at", "Tap to sync") ?: "Tap to sync"
                )

                val launchIntent = Intent(context, MainActivity::class.java).apply {
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                }
                val pendingIntent = PendingIntent.getActivity(
                    context,
                    0,
                    launchIntent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
                setOnClickPendingIntent(R.id.widget_root, pendingIntent)
                setOnClickPendingIntent(R.id.btn_add_entry, pendingIntent)
            }
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }
}
