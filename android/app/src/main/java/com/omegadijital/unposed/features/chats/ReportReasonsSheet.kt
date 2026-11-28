package com.omegadijital.unposed.features.chats

import androidx.compose.runtime.Composable
import com.omegadijital.unposed.core.ReportReason
import com.omegadijital.unposed.features.credits.ReportSheetContent
import com.omegadijital.unposed.features.credits.UnposedSheet

/** Raporlama nedenleri (kare ve sohbet için ortak). */
@Composable
fun ReportReasonsSheet(subtitle: String, onDismiss: () -> Unit, pick: (ReportReason) -> Unit) {
  UnposedSheet(onDismiss) { ReportSheetContent(subtitle, pick) }
}
