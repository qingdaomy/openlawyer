import Foundation

/// 清理模型输出里残留的 Markdown 标记，保证导出的合同是纯文本。
/// 注意：不处理下划线，合同签名栏的空白线需要保留。
public enum DocumentTextCleaner {
    public static func clean(_ text: String) -> String {
        let normalized = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        var output: [String] = []
        var inCodeBlock = false

        for raw in normalized.components(separatedBy: "\n") {
            var line = raw
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.hasPrefix("```") {
                inCodeBlock.toggle()
                continue
            }
            if inCodeBlock {
                output.append(line)
                continue
            }

            // 分隔线：--- / *** / ___
            if trimmed.range(of: "^(---+|\\*\\*\\*+|___+)$", options: .regularExpression) != nil {
                continue
            }

            // 标题井号
            line = line.replacingOccurrences(
                of: "^\\s*#{1,6}\\s*",
                with: "",
                options: .regularExpression
            )

            // 引用符号
            line = line.replacingOccurrences(
                of: "^\\s*>\\s?",
                with: "",
                options: .regularExpression
            )

            // Markdown 表格分隔行
            if trimmed.range(of: "^\\|?\\s*:?-{3,}", options: .regularExpression) != nil {
                continue
            }

            // Markdown 表格行转成普通文本
            let tableLine = line.trimmingCharacters(in: .whitespaces)
            if tableLine.hasPrefix("|"), tableLine.hasSuffix("|"),
               tableLine.filter({ $0 == "|" }).count >= 2 {
                let cells = tableLine
                    .split(separator: "|")
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty }
                line = cells.joined(separator: "    ")
            }

            // 无序列表符号
            line = line.replacingOccurrences(
                of: "^(\\s*)[-*+]\\s+",
                with: "$1· ",
                options: .regularExpression
            )

            // 加粗、行内代码
            line = line.replacingOccurrences(
                of: "\\*\\*(.+?)\\*\\*",
                with: "$1",
                options: .regularExpression
            )
            line = line.replacingOccurrences(
                of: "`([^`]+)`",
                with: "$1",
                options: .regularExpression
            )

            // Markdown 链接
            line = line.replacingOccurrences(
                of: "\\[([^\\]]+)\\]\\(([^\\)]+)\\)",
                with: "$1（$2）",
                options: .regularExpression
            )

            // 常见 HTML 标记
            line = line.replacingOccurrences(
                of: "<br\\s*/?>",
                with: "\n",
                options: .regularExpression
            )
            line = line.replacingOccurrences(
                of: "</?(strong|b|em|i|p|div|span|u)>",
                with: "",
                options: .regularExpression
            )

            output.append(line)
        }

        var joined = output.joined(separator: "\n")
        joined = joined.replacingOccurrences(
            of: "\n{3,}",
            with: "\n\n",
            options: .regularExpression
        )
        return joined.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func cleanInline(_ text: String) -> String {
        clean(text)
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
