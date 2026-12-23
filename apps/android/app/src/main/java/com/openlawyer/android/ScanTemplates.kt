package com.openlawyer.android

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.RectF
import kotlin.math.max
import kotlin.math.min

/// 证件模版中的一个拍摄位（坐标按 A4 页面 0..1 归一化）。
data class ScanTemplateSlot(
    val label: String,
    val aspect: Float,
    val x: Float,
    val y: Float,
    val w: Float,
    val h: Float
)

/// 证件扫描模版：按引导依次拍摄各面/各页，自动拼成一张标准 A4。
enum class ScanDocumentTemplate(
    val id: String,
    val title: String,
    val subtitle: String,
    val slots: List<ScanTemplateSlot>,
    val previewStyle: String
) {
    ID_CARD(
        "id_card", "身份证", "正反面合成一页 A4",
        listOf(
            ScanTemplateSlot("人像面", 1.586f, 0.10f, 0.12f, 0.80f, 0.356f),
            ScanTemplateSlot("国徽面", 1.586f, 0.10f, 0.54f, 0.80f, 0.356f)
        ), "two_card"
    ),
    PASSPORT(
        "passport", "护照", "资料页居中一页 A4",
        listOf(ScanTemplateSlot("护照资料页", 1.42f, 0.10f, 0.28f, 0.80f, 0.398f)), "single"
    ),
    HOUSEHOLD(
        "household", "户口本", "首页 + 本人页拼一页",
        listOf(
            ScanTemplateSlot("户口本首页", 1.36f, 0.10f, 0.09f, 0.80f, 0.416f),
            ScanTemplateSlot("本人页", 1.36f, 0.10f, 0.54f, 0.80f, 0.416f)
        ), "two_doc"
    ),
    HOUSEHOLD_SPLIT(
        "household_split", "户口本（拼图）", "两页拼成一张 A4",
        listOf(
            ScanTemplateSlot("第一页", 1.36f, 0.10f, 0.07f, 0.80f, 0.416f),
            ScanTemplateSlot("第二页", 1.36f, 0.10f, 0.53f, 0.80f, 0.416f)
        ), "two_doc"
    ),
    DRIVER_LICENSE(
        "driver_license", "驾照", "正页 + 副页合成一页",
        listOf(
            ScanTemplateSlot("驾驶证正页", 1.586f, 0.10f, 0.12f, 0.80f, 0.356f),
            ScanTemplateSlot("驾驶证副页", 1.586f, 0.10f, 0.54f, 0.80f, 0.356f)
        ), "two_card"
    ),
    VEHICLE_LICENSE(
        "vehicle_license", "行驶证", "正页 + 副页合成一页",
        listOf(
            ScanTemplateSlot("行驶证正页", 1.586f, 0.10f, 0.12f, 0.80f, 0.356f),
            ScanTemplateSlot("行驶证副页", 1.586f, 0.10f, 0.54f, 0.80f, 0.356f)
        ), "two_card"
    ),
    BANK_CARD(
        "bank_card", "银行卡", "正反面合成一页",
        listOf(
            ScanTemplateSlot("银行卡正面", 1.586f, 0.10f, 0.12f, 0.80f, 0.356f),
            ScanTemplateSlot("银行卡反面", 1.586f, 0.10f, 0.54f, 0.80f, 0.356f)
        ), "two_card"
    ),
    PROPERTY_CERT(
        "property_cert", "房产证", "证书内页居中一页",
        listOf(ScanTemplateSlot("房产证内页", 1.414f, 0.08f, 0.24f, 0.84f, 0.420f)), "single"
    ),
    BUSINESS_LICENSE(
        "business_license", "营业执照", "正本居中一页",
        listOf(ScanTemplateSlot("营业执照", 1.414f, 0.08f, 0.24f, 0.84f, 0.420f)), "single"
    ),
    GENERAL(
        "general", "更多证件", "通用单页证件模板",
        listOf(ScanTemplateSlot("证件页", 1.414f, 0.08f, 0.24f, 0.84f, 0.420f)), "single"
    );

    companion object {
        fun byId(id: String): ScanDocumentTemplate? = values().firstOrNull { it.id == id }
    }
}

object ScanTemplateComposer {
    private const val PAGE_WIDTH = 1240
    private const val PAGE_HEIGHT = 1754

    /// 把各拍摄位按模版排版合成一张 1240×1754（A4 比例）的白底页面。
    fun compose(template: ScanDocumentTemplate, bitmaps: List<Bitmap>): Bitmap {
        val page = Bitmap.createBitmap(PAGE_WIDTH, PAGE_HEIGHT, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(page)
        canvas.drawColor(Color.WHITE)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
        val borderPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#D9DEE7")
            style = Paint.Style.STROKE
            strokeWidth = 2f
        }
        template.slots.forEachIndexed { index, slot ->
            val source = bitmaps.getOrNull(index) ?: return@forEachIndexed
            val dst = RectF(
                slot.x * PAGE_WIDTH,
                slot.y * PAGE_HEIGHT,
                (slot.x + slot.w) * PAGE_WIDTH,
                (slot.y + slot.h) * PAGE_HEIGHT
            )
            val dstAspect = dst.width() / dst.height()
            val srcAspect = source.width.toFloat() / max(1, source.height)
            val src: Rect = if (srcAspect > dstAspect) {
                val cropWidth = (source.height * dstAspect).toInt().coerceAtLeast(1)
                val left = ((source.width - cropWidth) / 2).coerceAtLeast(0)
                Rect(left, 0, left + cropWidth, source.height)
            } else {
                val cropHeight = (source.width / dstAspect).toInt().coerceAtLeast(1)
                val top = ((source.height - cropHeight) / 2).coerceAtLeast(0)
                Rect(0, top, source.width, top + cropHeight)
            }
            canvas.drawBitmap(source, src, dst, paint)
            canvas.drawRect(dst, borderPaint)
        }
        return page
    }
}
