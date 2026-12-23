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

/// 样式标记写成 <标签>…</>，方便对照。
private func proof(_ source: String, isMarkdown: Bool = false) -> String {
    ReadingDocument(source: source, purpose: .proofreading(isMarkdown: isMarkdown)).markdown
        .replacing(pattern: "\(TextStyle.open)([^\(TextStyle.middle)]*)\(TextStyle.middle)", with: "<$1>")
        .replacingOccurrences(of: String(TextStyle.close), with: "</>")
}

private func testProofreading() {
    func tint(_ color: String) -> String { "color:color-mix(in srgb, \(color), var(--ink) var(--lift))" }
    // 显示不了的命令原样标出来
    expect(proof(#"用 \SI{3}{\meter}，见 \ref{eq:1}"#), #"用 <code.raw>\\SI\{3\}\{\\meter\}</>，见 <code.raw>\\ref\{eq\:1\}</>"#, "校对时原样标出")
    expect(proof(#"\cite[第 3 页]{a} \includegraphics[width=2cm]{a.png}"#), #"<code.raw>\\cite\[第 3 页\]\{a\}</> <code.raw>\\includegraphics\[width\=2cm\]\{a\.png\}</>"#, "可选参数")
    expect(proof(#"\foo{没有结尾"#), #"<code.raw>\\foo</>没有结尾"#, "参数没有结尾")
    expect(proof(#"\centering\small\label{x}\textbf{甲}\vspace{1cm}\noindent 乙"#), "<b>甲</> 乙", "本来就不显示的命令")
    let source = #"\section{A} 用 \SI{3}{\meter}，见 \ref{eq:1}"#
    expect(ReadingDocument(source: source).markdown, "## A\n\n 用 3，见", "朗读时照旧去掉")

    // 样式
    expect(proof(#"再把 \colorbox{lightgray}{--} 和引号"#), "再把 <mark background:lightgray;color:#17223b>–</> 和引号", "只有色块命令")
    expect(proof(#"\textcolor[HTML]{FF0000}{红}\textcolor{gray!50}{灰}\textcolor{mine}{自定义}"#),
           "<font \(tint("#FF0000"))>红</><font \(tint("color-mix(in srgb, gray 50%, white)"))>灰</><font>自定义</>", "颜色写法")
    expect(proof(#"\fcolorbox{red}{white}{框}\fbox{方}"#), "<mark background:white;color:#17223b>框</><span.box>方</>", "边框")
    expect(proof(#"\textbf{“引号”}后面，x\textsuperscript{2}，\textbf{见 \emph{a}}"#), "<b>“引号”</>后面，x<sup>2</>，<b>见 <i>a</></>", "粗体、上标和嵌套")
    expect(proof(#"{\bf 粗} 常规 {\color{red}红 {\it 斜} 红} 常规"#), "<b>粗</> 常规 <font \(tint("red"))>红 <i>斜</> 红</> 常规", "花括号内生效的样式")
    expect(proof("\\begin{center}\\bfseries 标题\\end{center}正文"), "<b>标题</>\n\n正文", "环境内生效的样式")
    expect(proof(#"\texttt{foo\_bar --x}，a*b*c，1 > 0"#), #"<code>foo\_bar --x</>，a\*b\*c，1 \> 0"#, "代码和普通符号不变形")
    expect(proof(#"caf\'e Erd\H{o}s \c{c} na\"{\i}ve 25\degree C \S 3"#), "café Erdős ç naïve 25°C §3", "重音和符号")
    expect(proof("\\begin{tabular}{cc}\\toprule[1pt]\\rowcolor{red}\\textbf{a} & \\ref{b} \\\\\\end{tabular}"), "| <b>a</> | <code.raw>\\\\ref\\{b\\}</> |\n| --- | --- |", "表格里")
    expect(proof("\\resizebox{\\textwidth}{!}{\\begin{tabular}{c}a\\end{tabular}}"), "| a |\n| --- |", "缩放盒子里的表格")
    expect(proof("\\begin{minted}{python}\na_b\n\\end{minted}"), "```\na_b\n```", "minted 代码")

    // 引号、注释和可选参数
    expect(proof("He said `yes' and then `no' to $x$."), "He said ‘yes’ and then ‘no’ to \u{E000}0\u{E001}.", "单引号不是代码")
    expect(proof("\\verb|a_b| 和 ``双引号''"), "`a_b` 和 “双引号”", "verb 和双引号")
    expect(proof("\\resizebox{\\textwidth}{!}{%\n\\begin{tabular}{c}a\\end{tabular}%\n}"), "| a |\n| --- |", "行尾的百分号")
    expect(proof("增长 50% 以上\n\n下一段 100\\%"), "增长 50<code.raw>\\% 以上</>\n\n下一段 100%", "没转义的百分号后面会被当成注释，要标出来")
    expect(proof("甲 %\n\n乙"), "甲\n\n乙", "行尾百分号不合并段落")
    expect(proof("甲\n\n% 注释\n乙"), "甲\n\n乙", "整行注释不合并段落")
    expect(proof(#"\makebox[3cm][c]{名} \citep[见][第 3 页]{k} \caption[短]{长}"#), #"名 <code.raw>\\citep\[见\]\[第 3 页\]\{k\}</>"# + "\n\n长", "多个可选参数")
    expect(proof(#"\newcommand{\x}[1]{定义}正文 \textbf [注] 完"#), #"正文  \[注\] 完"#, "没有必选参数时方括号是正文")
    expect(proof(#"{\bfseries 粗 \normalfont 常规}后"#), "<b>粗 <span.normal>常规</></>后", "恢复常规字体")
    expect(proof("甲\\\\*乙\\\\*[2pt]丙"), "甲\n乙\n丙", "带星号的换行")

    // 表格按最外层拆分
    expect(proof("\\begin{tabular}{cc}\\url{x?a=1&b=2} & \\makecell[l]{甲\\\\乙} \\\\ --- & a\\&b \\\\[2pt] c & d\\end{tabular}"),
           "| x\\?a\\=1\\&b\\=2 | 甲 乙 |\n| --- | --- |\n| — | a&b |\n| c | d |", "花括号里的 & 和换行")
    expect(proof("\\begin{tabular}{cc}a & {b \\\\ c & d\\end{tabular}"), "| a | b |\n| --- | --- |\n| c | d |", "花括号不配对时仍能拆分")

    // Markdown 格式不能按 LaTeX 改写
    expect(proof("# 题\n\n\\textcolor{red}{~~旧~~ --force {x}}", isMarkdown: true), "# 题\n\n<font \(tint("red"))>~~旧~~ --force {x}</>", "命令里的 Markdown")
    expect(proof("## 标题\n\n**粗** a*b {x} C:\\Users -- \\ref{a}", isMarkdown: true), "## 标题\n\n**粗** a*b {x} C:\\Users -- <code.raw>\\\\ref\\{a\\}</>", "Markdown 里的命令")
    expect(proof("只有 *强调* 和 {x}", isMarkdown: true), "只有 *强调* 和 {x}", "没有命令的 Markdown")

    // 颜色
    expect(LatexStyles.color("0.5, 0,1", model: "rgb"), "rgb(128, 0, 255)", "rgb")
    expect(LatexStyles.color("300,0,0", model: "RGB"), nil, "超出范围")
    expect(LatexStyles.color("blue!10!yellow"), "color-mix(in srgb, blue 10%, yellow)", "混合两种颜色")
    expect(LatexStyles.color("red\" onload=\"x"), nil, "不认识的颜色不进样式")
    expect(speech(#"\textcolor{red}{警告}，\colorbox{gray!20}{注意}。"#), "警告，注意。", "朗读时不读颜色名")

    expect(OCRFormat.allCases.filter { !$0.hasPreview }, [.plain], "只有纯文本不预览")
}

func runDocumentTests() {
    testProofreading()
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
