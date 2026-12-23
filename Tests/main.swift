import Foundation

var failures = 0
var total = 0

func expect<T: Equatable>(_ actual: T, _ expected: T, _ label: String, line: Int = #line) {
    total += 1
    if actual != expected {
        failures += 1
        print("✗ [\(line)] \(label)\n    期望：\(expected)\n    实际：\(actual)")
    }
}

func expectTrue(_ condition: Bool, _ label: String, line: Int = #line) {
    expect(condition, true, label, line: line)
}

runMathTests()
runDocumentTests()
runServiceTests()
runReviewTests()

print(failures == 0 ? "全部通过：\(total) 项" : "失败 \(failures) 项，共 \(total) 项")
exit(failures == 0 ? 0 : 1)
