import Foundation

// Run from the checkout root on macOS. Test the actual predicate, not a
// translation or a substring assertion. The controller also caps the sum
// of providers across items before processing a single one.
let plist = try Data(contentsOf: URL(fileURLWithPath: "ios/HomerShare/Info.plist"))
guard let root = try PropertyListSerialization.propertyList(from: plist, options: [], format: nil) as? NSDictionary,
      let rule = root.value(forKeyPath: "NSExtension.NSExtensionAttributes.NSExtensionActivationRule") as? String
else { fatalError("Missing HomerShare activation rule") }
let accepts = NSPredicate(format: rule)
typealias Item = [String: Any]

func item(_ providers: [[String]], plain: String? = nil) -> Item {
    var data: Item = ["attachments": providers.map { ["registeredTypeIdentifiers": $0] }]
    data["attributedContentText"] = plain
    return data
}

let pdf = ["com.adobe.pdf"], text = ["public.utf8-plain-text"], email = ["public.email-message"]
let image = ["public.image"]
let cases: [([Item], Bool)] = [
    ([], false), ([item([])], false), ([item([], plain: "Selected")], true),
    ([["attributedContentText": "Selected"]], true),
    ([item([["public.plain-text"]])], true),
    ([item([["public.utf16-plain-text"]])], true),
    ([item([["public.utf16-external-plain-text"]])], true),
    ([item([["com.apple.mail.email"]])], true),
    ([item([text])], true), ([item([email])], true), ([item([pdf])], true),
    ([item([text, pdf, email])], true), ([item([image, pdf])], false),
    ([item([pdf]), item([email, text])], true), ([item([pdf]), item([image])], false),
    ([item([image], plain: "Title only")], false),
    ([item([["public.html"], ["public.rtf"]])], false),
    ([item([["public.url"]])], false), ([item([["public.file-url"]])], false),
    ([item([["public.file-url", "com.adobe.pdf"]])], true),
    ([item(Array(repeating: pdf, count: 11))], false),
    ([item(Array(repeating: pdf, count: 10))], true),
    (Array(repeating: item([pdf]), count: 11), false)
]

for (index, check) in cases.enumerated() {
    let accepted = accepts.evaluate(with: ["extensionItems": check.0])
    guard accepted == check.1 else { fatalError("HomerShare activation failed for selection \(index + 1)") }
}
print("HomerShare activation passed \(cases.count) selection cases.")
