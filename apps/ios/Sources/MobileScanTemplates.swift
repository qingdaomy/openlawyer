import UIKit
import SwiftUI

struct MobileScanTemplateSlot: Hashable {
    let label: String
    let x: CGFloat
    let y: CGFloat
    let w: CGFloat
    let h: CGFloat
}

struct MobileScanTemplate: Identifiable, Hashable {
    let id: String
    let title: String
    let subtitle: String
    let slots: [MobileScanTemplateSlot]

    static let all: [MobileScanTemplate] = [
        MobileScanTemplate(id: "id_card", title: "身份证", subtitle: "正反面合成一页 A4", slots: [
            MobileScanTemplateSlot(label: "人像面", x: 0.10, y: 0.12, w: 0.80, h: 0.356),
            MobileScanTemplateSlot(label: "国徽面", x: 0.10, y: 0.54, w: 0.80, h: 0.356)
        ]),
        MobileScanTemplate(id: "passport", title: "护照", subtitle: "资料页居中一页 A4", slots: [
            MobileScanTemplateSlot(label: "护照资料页", x: 0.10, y: 0.28, w: 0.80, h: 0.398)
        ]),
        MobileScanTemplate(id: "household", title: "户口本", subtitle: "首页 + 本人页拼一页", slots: [
            MobileScanTemplateSlot(label: "户口本首页", x: 0.10, y: 0.09, w: 0.80, h: 0.416),
            MobileScanTemplateSlot(label: "本人页", x: 0.10, y: 0.54, w: 0.80, h: 0.416)
        ]),
        MobileScanTemplate(id: "household_split", title: "户口本（拼图）", subtitle: "两页拼成一张 A4", slots: [
            MobileScanTemplateSlot(label: "第一页", x: 0.10, y: 0.07, w: 0.80, h: 0.416),
            MobileScanTemplateSlot(label: "第二页", x: 0.10, y: 0.53, w: 0.80, h: 0.416)
        ]),
        MobileScanTemplate(id: "driver_license", title: "驾照", subtitle: "正页 + 副页合成一页", slots: [
            MobileScanTemplateSlot(label: "驾驶证正页", x: 0.10, y: 0.12, w: 0.80, h: 0.356),
            MobileScanTemplateSlot(label: "驾驶证副页", x: 0.10, y: 0.54, w: 0.80, h: 0.356)
        ]),
        MobileScanTemplate(id: "vehicle_license", title: "行驶证", subtitle: "正页 + 副页合成一页", slots: [
            MobileScanTemplateSlot(label: "行驶证正页", x: 0.10, y: 0.12, w: 0.80, h: 0.356),
            MobileScanTemplateSlot(label: "行驶证副页", x: 0.10, y: 0.54, w: 0.80, h: 0.356)
        ]),
        MobileScanTemplate(id: "bank_card", title: "银行卡", subtitle: "正反面合成一页", slots: [
            MobileScanTemplateSlot(label: "银行卡正面", x: 0.10, y: 0.12, w: 0.80, h: 0.356),
            MobileScanTemplateSlot(label: "银行卡反面", x: 0.10, y: 0.54, w: 0.80, h: 0.356)
        ]),
        MobileScanTemplate(id: "property_cert", title: "房产证", subtitle: "证书内页居中一页", slots: [
            MobileScanTemplateSlot(label: "房产证内页", x: 0.08, y: 0.24, w: 0.84, h: 0.420)
        ]),
        MobileScanTemplate(id: "business_license", title: "营业执照", subtitle: "正本居中一页", slots: [
            MobileScanTemplateSlot(label: "营业执照", x: 0.08, y: 0.24, w: 0.84, h: 0.420)
        ]),
        MobileScanTemplate(id: "general", title: "更多证件", subtitle: "通用单页证件模板", slots: [
            MobileScanTemplateSlot(label: "证件页", x: 0.08, y: 0.24, w: 0.84, h: 0.420)
        ])
    ]
}

enum MobileScanTemplateComposer {
    static func compose(template: MobileScanTemplate, images: [UIImage]) -> UIImage {
        let size = CGSize(width: 1240, height: 1754)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            for (index, slot) in template.slots.enumerated() where index < images.count {
                let image = images[index]
                let dst = CGRect(
                    x: slot.x * size.width,
                    y: slot.y * size.height,
                    width: slot.w * size.width,
                    height: slot.h * size.height
                )
                let scale = max(dst.width / max(image.size.width, 1), dst.height / max(image.size.height, 1))
                let drawSize = CGSize(width: image.size.width * scale, height: image.size.height * scale)
                let drawRect = CGRect(
                    x: dst.midX - drawSize.width / 2,
                    y: dst.midY - drawSize.height / 2,
                    width: drawSize.width,
                    height: drawSize.height
                )
                context.cgContext.saveGState()
                UIBezierPath(rect: dst).addClip()
                image.draw(in: drawRect)
                context.cgContext.restoreGState()
                UIColor(white: 0.86, alpha: 1).setStroke()
                let border = UIBezierPath(rect: dst)
                border.lineWidth = 2
                border.stroke()
            }
        }
    }
}
