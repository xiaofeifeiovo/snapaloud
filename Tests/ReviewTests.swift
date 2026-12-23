import Foundation

/// 代码审查发现的问题，每条对应一个复现例子。
func runReviewTests() {
    func markdown(_ source: String) -> String { ReadingDocument(source: source).markdown }
    func speech(_ source: String) -> String {
        ReadingDocument(source: source).segments().map { segment -> String in
            if case .speech(let text, _) = segment { return text }
            return "<停顿>"
        }.joined(separator: "|")
    }
    func mathCount(_ source: String) -> Int { ReadingDocument(source: source).maths.count }
    func zh(_ latex: String) -> String? { MathSpeaker.speak(latex, language: .chinese, limits: .init(chineseCharacters: 99)) }
    func en(_ latex: String) -> String? { MathSpeaker.speak(latex, language: .english, limits: .init(englishWords: 99)) }

    // tabular* 不能吞掉后面的正文
    expect(markdown("\\begin{tabular*}{\\textwidth}{ll} a & b \\\\ 1 & 2 \\\\ \\end{tabular*}\n\n后文"),
           "| a | b |\n| --- | --- |\n| 1 | 2 |\n\n后文", "tabular*")
    expectTrue(markdown("\\begin{tabular}{ll} a & b\n\n后文").contains("后文"), "没有结尾的表格不丢正文")
    expect(markdown("\\begin{verbatim*}\na {$x$} -- b\n\\end{verbatim*}\n后文"), "```\na {$x$} -- b\n```\n\n后文", "verbatim* 原样保留")

    // 混有个别 LaTeX 命令的 Markdown
    let mixed = "\\text{[?]} 如下\n\n| 甲 | 乙 |\n| --- | --- |\n| 1 | 2 |\n\n```c\nint main() { return i--; }\n```\n\n行内 `{a--}` 和 ~~删除~~"
    expectTrue(markdown(mixed).contains("| --- | --- |"), "表格分隔行不变")
    expectTrue(markdown(mixed).contains("int main() { return i--; }"), "代码块不变")
    expectTrue(markdown(mixed).contains("`{a--}`") && markdown(mixed).contains("~~删除~~"), "行内代码和删除线不变")
    expectTrue(markdown("\\section{甲}\n\n```\nf() { i--; }\n```").contains("f() { i--; }"), "LaTeX 正文里的代码块不变")

    // 行内代码里的命令不是公式
    expect(mathCount("使用 `\\frac{a}{b}` 命令"), 0, "行内代码里的命令")
    expect(mathCount("`\\alpha`"), 0, "整行都是行内代码")

    // Shell 命令不是公式
    for source in ["export PATH=$HOME/bin:$PATH", "echo $A/$B", "echo $MY_VAR and $X", "cp \"$SRC\" \"$DST\"", "$(\"#a\").on($x)"] {
        expect(mathCount(source), 0, source)
    }
    expect(mathCount("the $n$th term and $k$-means, $ x_1 $"), 3, "$n$th 仍是公式")

    // 复合不是角度
    expect(zh("f \\circ g"), "f 复合 g", "函数复合"); expect(en("f \\circ g"), "f composed with g", "函数复合")
    expect(zh("90^\\circ"), "90 度", "角度"); expect(zh("90°"), "90 度", "Unicode 角度")

    // 转置
    expect(zh("x^T y"), "x 的转置 y", "小写向量转置"); expect(en("\\mathbf{x}^T"), "x transpose", "粗体转置")
    expect(zh("2^T"), "2 的 T 次方", "数字的乘方")

    expect(en("O(n \\log n)"), "O of the quantity n log n", "复杂度")
    expect(speech("方程（$a \\neq 0$）有解"), "方程（a 不等于 0）有解。", "全角括号旁不留空格")

    // \label 不影响渲染
    expect(ReadingDocument(source: "$$a=b \\label{eq:1}$$").maths.first?.latex, "a=b", "$$ 里的标签")

    runAmbiguityTest(language: .chinese)
    runAmbiguityTest(language: .english)
}

// MARK: - 读法歧义

/// 枚举小公式，代入数值。读法相同而数值不同，就说明听的人会理解错。
private struct Sample {
    var latex: String
    var value: Double
    /// 直接放进乘方、乘积时是否要加括号：0 单项，1 乘积，2 和差。
    var level: Int
}

private func runAmbiguityTest(language: SpeechLanguage) {
    let atoms = [Sample(latex: "a", value: 2.3, level: 0), Sample(latex: "b", value: 3.7, level: 0), Sample(latex: "2", value: 2, level: 0)]
    func grouped(_ sample: Sample, above level: Int) -> String {
        sample.level > level ? "(\(sample.latex))" : sample.latex
    }
    func combine(_ left: [Sample], _ right: [Sample]) -> [Sample] {
        var result: [Sample] = []
        for x in left {
            result.append(Sample(latex: "\\sqrt{\(x.latex)}", value: sqrt(abs(x.value)), level: 0))
            result.append(Sample(latex: "|\(x.latex)|", value: abs(x.value - 5) + 0.01, level: 0))
            result.append(Sample(latex: "f(\(x.latex))", value: cos(x.value) + 7, level: 0))
            result.append(Sample(latex: "\\sin(\(x.latex))", value: sin(x.value) + 11, level: 0))
            result.append(Sample(latex: "x_{\(x.latex)}", value: exp(-x.value) + 13, level: 0))
            result.append(Sample(latex: "\(grouped(x, above: -1 + (x.latex.count == 1 ? 1 : 0)))^2", value: x.value * x.value, level: 1))
            for y in right {
                result.append(Sample(latex: "\(x.latex)+\(y.latex)", value: x.value + y.value, level: 2))
                result.append(Sample(latex: "\(x.latex)-\(grouped(y, above: 1))", value: x.value - y.value, level: 2))
                result.append(Sample(latex: "\\frac{\(x.latex)}{\(y.latex)}", value: x.value / y.value, level: 1))
                result.append(Sample(latex: "\(grouped(x, above: 1)) \\cdot \(grouped(y, above: 1))", value: x.value * y.value, level: 1))
                if x.latex.count == 1 {
                    result.append(Sample(latex: "\(x.latex)^{\(y.latex)}", value: pow(x.value, y.value), level: 1))
                }
            }
        }
        return result
    }
    let first = atoms + combine(atoms, atoms)
    let all = first + combine(first, atoms) + combine(atoms, first)

    var seen: [String: Sample] = [:]
    var collisions: [String] = []
    var spokenCount = 0
    for sample in all {
        guard let spoken = MathSpeaker.speak(sample.latex, language: language,
                                             limits: .init(chineseCharacters: 99, englishWords: 99)) else { continue }
        spokenCount += 1
        if let other = seen[spoken] {
            if abs(other.value - sample.value) > 1e-6 * max(1, abs(sample.value)) {
                collisions.append("\(other.latex)  与  \(sample.latex)  都读作“\(spoken)”")
            }
        } else {
            seen[spoken] = sample
        }
    }
    total += 1
    if !collisions.isEmpty {
        failures += 1
        print("✗ \(language.rawValue)：\(all.count) 个公式里有 \(collisions.count) 处读法歧义")
        collisions.prefix(14).forEach { print("    \($0)") }
    } else {
        print("读法歧义检查 \(language.rawValue)：\(spokenCount)/\(all.count) 个公式能读，没有歧义")
    }
}
