import Foundation

private func speech(_ source: String, limits: MathSpeaker.Limits = .init()) -> String {
    ReadingDocument(source: source).segments(limits: limits).map { segment in
        switch segment {
        case .speech(let text, _): return text
        case .pause: return "<停顿>"
        }
    }.joined(separator: "|")
}

private func maths(_ source: String) -> [String] {
    ReadingDocument(source: source).maths.map { ($0.display ? "D:" : "I:") + $0.latex }
}

func runDocumentTests() {
    let long = "\\int_0^1 f(x)\\,dx = \\sum_{n=1}^{\\infty} \\frac{a_n}{n+1}"

    // 公式识别
    expect(maths("设 $x$ 与 \\(y\\)，$$z$$ 和 \\[w\\]"), ["I:x", "I:y", "D:z", "D:w"], "四种定界符")
    expect(maths("一个 $5，另一个 $10"), [], "中文金额")
    expect(maths("It costs $5 and $10 today."), [], "英文金额")
    expect(maths("Pay US$5 or HK$ later"), [], "币种")
    expect(maths("价格 \\$5，变量 $a$"), ["I:a"], "转义的美元符号")
    expect(maths("`$x$` 是代码"), [], "行内代码")
    expect(maths("示例：\n```\nlet a = \"$x$\"\n```\n完"), [], "代码块")
    expect(maths("\\begin{align}a&=b\\\\&=c\\end{align}"), ["D:\\begin{align}a&=b\\\\&=c\\end{align}"], "环境")
    expect(maths("\\begin{equation}\\label{eq:1}a=b\\end{equation}"), ["D:\\begin{equation}a=b\\end{equation}"], "去掉标签")
    expect(maths("\\frac{a}{b} + 1"), ["D:\\frac{a}{b} + 1"], "整行裸公式")
    expect(maths("设 \\alpha 为常数"), ["I:\\alpha"], "中文里的裸命令")
    expect(maths("The value \\frac{a}{b} should be small"), ["I:\\frac{a}{b}"], "英文里的裸命令")
    expect(maths("C:\\Users\\test"), [], "Windows 路径")

    // 朗读
    expect(speech("设 $x$ 为实数，$n$ 为正整数。"), "设 x 为实数，n 为正整数。", "短公式照读")
    expect(speech("由 $\(long)$ 可知结论成立。"), "由，可知结论成立。", "行内长公式换短停顿")
    expect(speech("由此可得\n\n$$\(long)$$\n\n证毕。"), "由此可得。|<停顿>|证毕。", "独立长公式换静音")
    expect(speech("质能方程\n\n$$E=mc^2$$\n\n非常有名。"), "质能方程。E 等于 m c 的平方。非常有名。", "独立短公式照读")
    expect(speech("Let $x^2$ be given."), "Let x squared be given.", "英文段落")
    expect(speech("$$\(long)$$"), "", "只有长公式")
    expect(speech("$$\(long)$$\n\n$$\(long)$$\n\n结束"), "结束。", "开头的停顿去掉")
    expect(speech("甲\n\n$$\(long)$$\n\n$$\(long)$$\n\n乙"), "甲。|<停顿>|乙。", "连续停顿合并")
    expect(speech(""), "", "空文本")
    expect(speech("。。。"), "", "只有标点")

    // Markdown
    expect(speech("# 标题\n\n**重点**和*斜体*，见[文档](https://a.b/c)。"), "标题。重点和斜体，见文档。", "Markdown 标记")
    expect(speech("- 甲\n- 乙"), "甲。乙。", "列表")
    expect(speech("| 名称 | 值 |\n| --- | --- |\n| 甲 | $x^2$ |"), "名称，值。甲，x 的平方。", "表格")
    expect(speech("2*3*4 等于 24"), "2*3*4 等于 24。", "乘号不是斜体")
    expect(speech("打开 https://example.com/a?b=1 查看"), "打开 链接 查看。", "网址")
    expect(speech("snake_case_name 是变量名"), "snake_case_name 是变量名。", "下划线")

    // LaTeX 正文
    let latex = "\\section{引言}\n\n设 $x>0$，则\\textbf{显然}成立\\cite{a}，见式 \\eqref{eq:1}。\n\\begin{itemize}\n\\item 第一\n\\item 第二\n\\end{itemize}"
    expect(speech(latex), "引言。设 x 大于 0，则显然成立，见式。第一。|第二。", "LaTeX 正文")
    expectTrue(!speech(latex).contains("\\"), "不念反斜杠")
    expect(ReadingDocument(source: "\\subsection*{方法}\n\\begin{enumerate}\n\\item 甲\n\\item 乙\n\\end{enumerate}").markdown,
           "### 方法\n\n1. 甲\n\n2. 乙", "编号列表转 Markdown")
    expect(ReadingDocument(source: "\\begin{tabular}{ll}\\hline a & b\\\\ 1 & 2\\\\ \\hline\\end{tabular}").markdown,
           "| a | b |\n| --- | --- |\n| 1 | 2 |", "表格转 Markdown")
    expect(speech("增长了 50\\%，合计 \\$20。"), "增长了 50%，合计 $20。", "转义字符")
    expect(speech("```latex\n设 $x$ 为实数。\n```"), "设 x 为实数。", "外层代码块")

    // 换行
    let wrapped = "This is a long line of text copied from a paper that was wrapped in the mid-\ndle of a sentence and it should be joined back together before it is\nread aloud."
    expect(speech(wrapped), "This is a long line of text copied from a paper that was wrapped in the middle of a sentence and it should be joined back together before it is read aloud.", "硬换行")
    expect(speech("春眠不觉晓\n处处闻啼鸟"), "春眠不觉晓。处处闻啼鸟。", "短行不合并")

    // 分段
    expect(SpeechPlanner.sentences(in: "Dr. Smith has 3.14 apples. He is happy!"), ["Dr. Smith has 3.14 apples.", "He is happy!"], "英文断句")
    let article = String(repeating: "这是一句用来测试分段的普通中文句子，长度大约三十个字左右。", count: 100)
    let segments = ReadingDocument(source: article).segments()
    let texts = segments.compactMap { segment -> String? in
        if case .speech(let text, _) = segment { return text }
        return nil
    }
    expect(texts.joined(), article, "长文本分段不丢字")
    expectTrue(texts.allSatisfy { SpeechPlanner.weight($0) <= SpeechPlanner.maxWeight }, "每段不超过上限")
    expectTrue(SpeechPlanner.weight(texts[0]) < 120, "第一段要短")
    expectTrue(zip(texts, texts.dropFirst()).prefix(3).allSatisfy { $0.count < $1.count }, "前几段逐步加长")
    let endless = String(repeating: "字", count: 1200)
    let pieces = SpeechPlanner.splitLong(endless)
    expect(pieces.joined(), endless, "没有标点的超长句")
    expectTrue(pieces.allSatisfy { SpeechPlanner.weight($0) <= SpeechPlanner.maxWeight }, "超长句每段不超过上限")

    // 语种
    expect(SpeechLanguage.detect("使用 ScreenCaptureKit 截屏"), .chinese, "夹英文术语的中文")
    expect(SpeechLanguage.detect("The word 你好 means hello in many contexts"), .english, "夹中文的英文")
    expect(SpeechLanguage.detect("123"), nil, "没有文字")
}
