package com.wang.lingfer.screen

import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.net.Uri
import com.wang.lingfer.PdfShareInbox

internal fun verifyPdfShareIntents(context: Context) {
    val pdf = Uri.parse("content://external.pdf.provider/doc/fixture.pdf")
    val open = Intent(Intent.ACTION_VIEW).setDataAndType(pdf, "application/pdf")
        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    val send = Intent(Intent.ACTION_SEND).setType("application/pdf")
        .putExtra(Intent.EXTRA_STREAM, pdf)
        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    check(PdfShareInbox.sharedUri(open) == pdf) { "PDF VIEW did not preserve its granted URI" }
    check(PdfShareInbox.sharedUri(send) == pdf) { "PDF SEND did not preserve its granted stream" }
    val clipOnly = Intent(Intent.ACTION_SEND).setType("application/pdf")
        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        .apply { clipData = ClipData.newRawUri("PDF", pdf) }
    check(PdfShareInbox.sharedUri(clipOnly) == pdf)
    val other = Uri.parse("content://external.pdf.provider/doc/other.pdf")
    val conflicting = Intent(send).apply { clipData = ClipData.newRawUri("Other", other) }
    check(PdfShareInbox.sharedUri(conflicting) == null)
    check(PdfShareInbox.sharedUri(Intent(open).setFlags(0)) == null)
    check(PdfShareInbox.sharedUri(Intent(open).setDataAndType(pdf, "text/plain")) == null)
    val file = Uri.parse("file:///private/fixture.pdf")
    val traversal = Uri.parse("content://external.pdf.provider/safe/%2e%2e/fixture.pdf")
    check(PdfShareInbox.sharedUri(Intent(open).setDataAndType(file, "application/pdf")) == null)
    check(PdfShareInbox.sharedUri(Intent(open).setDataAndType(traversal, "application/pdf")) == null)
    check(PdfShareInbox.grantedPdf(context, open) == null) { "A forged flag was accepted as a URI grant" }
    val own = Uri.parse("content://${context.packageName}.fixture/file")
    check(PdfShareInbox.grantedPdf(context, Intent(open).setDataAndType(own, "application/pdf")) == null)
    check(PdfShareInbox.safeFileName("  报告\\1/标题?.PDF  ") == "报告_1_标题_.pdf")
    check(PdfShareInbox.safeFileName("📚".repeat(100)).toByteArray().size <= 244)
}
