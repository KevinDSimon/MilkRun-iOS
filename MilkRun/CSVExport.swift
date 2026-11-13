import CoreTransferable
import Foundation
import UniformTypeIdentifiers

/// The log as a CSV file for the Share sheet. Same columns as the web app's export.
struct CSVExport: Transferable {
    struct Row {
        let startedAt: Date, recipe: String, minutes: Int
        let left: Double, right: Double, vacuum: Int?, note: String
    }

    let rows: [Row]

    init(_ entries: [LogEntry]) {
        rows = entries.sorted { $0.startedAt < $1.startedAt }.map {
            Row(startedAt: $0.startedAt, recipe: $0.recipe, minutes: $0.minutes,
                left: $0.left, right: $0.right, vacuum: $0.vacuum, note: $0.note)
        }
    }

    var text: String {
        let date = DateFormatter(), time = DateFormatter()
        date.locale = Locale(identifier: "en_US_POSIX"); date.dateFormat = "yyyy-MM-dd"
        time.locale = Locale(identifier: "en_US_POSIX"); time.dateFormat = "HH:mm"
        func q(_ v: Any?) -> String {
            "\"" + String(describing: v ?? "").replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        var lines = [["date", "time", "session", "minutes", "left_oz", "right_oz", "total_oz", "max_vacuum", "note"].map(q).joined(separator: ",")]
        for r in rows {
            lines.append([date.string(from: r.startedAt), time.string(from: r.startedAt), r.recipe, String(r.minutes),
                          ounces(r.left), ounces(r.right), ounces(r.left + r.right),
                          r.vacuum.map(String.init) ?? "", r.note].map(q).joined(separator: ","))
        }
        return lines.joined(separator: "\n")
    }

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .commaSeparatedText) { export in
            let df = DateFormatter()
            df.locale = Locale(identifier: "en_US_POSIX"); df.dateFormat = "yyyy-MM-dd"
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("pump-log-\(df.string(from: Date())).csv")
            try export.text.write(to: url, atomically: true, encoding: .utf8)
            return SentTransferredFile(url)
        }
    }
}
