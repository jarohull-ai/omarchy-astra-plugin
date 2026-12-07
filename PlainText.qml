import QtQuick

// Plain-text wrapper enforcing Text.PlainText across the entire plugin so
// untrusted daemon/process/network strings can never be parsed as rich text.
Text {
  textFormat: Text.PlainText
}
