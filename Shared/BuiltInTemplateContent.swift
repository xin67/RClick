//
//  BuiltInTemplateContent.swift
//  RClick
//
//  Minimal valid starter content for text, rich-text, web, programming, and data templates.
//

import Foundation

nonisolated enum BuiltInTemplateContent {
    static func defaultContent(forExtension ext: String) -> Data? {
        let clean = ext.hasPrefix(".") ? String(ext.dropFirst()).lowercased() : ext.lowercased()
        switch clean {
        case "rtf":
            return Data("{\\rtf1\\ansi\\deff0\n}".utf8)
        case "json":
            return Data("{\n  \n}\n".utf8)
        case "html", "htm":
            return Data("""
            <!DOCTYPE html>
            <html lang="zh-CN">
            <head>
              <meta charset="UTF-8">
              <meta name="viewport" content="width=device-width, initial-scale=1.0">
              <title>Document</title>
            </head>
            <body>
            </body>
            </html>
            """.utf8)
        case "xml":
            return Data("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<root>\n</root>\n".utf8)
        case "sh":
            return Data("#!/usr/bin/env bash\nset -euo pipefail\n\n".utf8)
        case "py":
            return Data("#!/usr/bin/env python3\n\n".utf8)
        case "swift":
            return Data("import Foundation\n\n".utf8)
        case "vue":
            return Data("""
            <template>
              <div></div>
            </template>

            <script setup lang="ts">
            </script>

            <style scoped>
            </style>
            """.utf8)
        default:
            return nil
        }
    }
}
