// Invoked by check-guide-engine.mjs with two trusted scripts from the checkout.
// No browser, JS filesystem bridge, service client or device session.
import Foundation
import JavaScriptCore

struct Scripts: Decodable {
    let source: String
    let harness: String
    let questions: String
}

func check(_ scripts: Scripts) -> Bool {
    guard let context = JSContext() else { return false }
    var problems = [String]()
    var starts = 0
    context.exceptionHandler = { _, exception in
        problems.append(exception?.toString() ?? "Unknown script error")
        if let stack = exception?.forProperty("stack")?.toString() { problems.append(stack) }
    }
    // Set up the simulated controls before running the real script, just
    // as the Node fixture does. Give each script its own name in a trace.
    let activate: @convention(block) () -> Void = { [weak context] in
        starts += 1
        if starts == 1 {
            context?.evaluateScript(
                scripts.source, withSourceURL: URL(string: "file:///Homer%20Seattle.html"))
        }
    }
    context.setObject(activate, forKeyedSubscript: "activateLocalGuide" as NSString)
    context.setObject(scripts.questions, forKeyedSubscript: "exampleQuestions" as NSString)
    context.evaluateScript(scripts.harness, withSourceURL: URL(string: "file:///exercise.js"))
    let outcome = context.objectForKeyedSubscript("outcome")?.toString() ?? "No result"
    let zone = ProcessInfo.processInfo.environment["TZ"] ?? ""
    print(zone, outcome)
    for problem in problems { print(problem) }

    // Verify the observed offset in the engine for 2024-01-15, including
    // a date across the international date line. An unfinished run fails.
    let offsets = [
        "America/Los_Angeles": 480, "America/New_York": 300, "Pacific/Honolulu": 600,
        "Pacific/Kiritimati": -840,
    ]
    guard let expected = offsets[zone] else { return false }
    return problems.isEmpty && starts == 1
        && outcome.hasPrefix("OK bids | counts | family | delivery | quotes | es | calendar ")
        && outcome.hasSuffix(" | photo 4 | paper 6 | edited list 6 | copied 4 | charge 14 | help 439 | offset \(expected) | dates")
}

do {
    let input = FileHandle.standardInput.readDataToEndOfFile()
    let scripts = try JSONDecoder().decode(Scripts.self, from: input)
    if !check(scripts) { exit(1) }
} catch {
    print("Could not load guide exercise")
    exit(1)
}
