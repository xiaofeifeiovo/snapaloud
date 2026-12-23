import Foundation

func runMathTests() {
    func zh(_ latex: String, _ expected: String?, line: Int = #line) {
        expect(MathSpeaker.speak(latex, language: .chinese), expected, "中文 \(latex)", line: line)
    }
    func en(_ latex: String, _ expected: String?, line: Int = #line) {
        expect(MathSpeaker.speak(latex, language: .english), expected, "英文 \(latex)", line: line)
    }

    // 方案第 4.2 节的表格
    zh("x", "x"); en("x", "x")
    zh("\\alpha", "阿尔法"); en("\\alpha", "alpha")
    zh("x^2", "x 的平方"); en("x^2", "x squared")
    zh("a_n > 0", "a n 大于 0"); en("a_n > 0", "a n is greater than 0")
    zh("\\frac{a}{b}", "b 分之 a"); en("\\frac{a}{b}", "a over b")
    zh("E=mc^2", "E 等于 m c 的平方"); en("E=mc^2", "E equals m c squared")
    zh("x=\\frac{-b\\pm\\sqrt{b^2-4ac}}{2a}", nil); en("x=\\frac{-b\\pm\\sqrt{b^2-4ac}}{2a}", nil)
    zh("\\int_0^1 f(x)\\,dx = \\sum_{n=1}^{\\infty} a_n", nil)
    zh("\\begin{pmatrix}1&0\\\\0&1\\end{pmatrix}", nil)
    zh("f(x)=\\begin{cases}1 & x>0\\\\0 & x\\le 0\\end{cases}", nil)
    zh("a &= b \\\\ &= c", nil)

    // 常见写法
    zh("f(x)", "f x"); en("f(x)", "f of x")
    zh("f'(x)", "f 撇 x"); en("f'(x)", "f prime of x")
    zh("x \\in \\mathbb{R}^n", "x 属于 R n")
    zh("x \\le 1", "x 小于等于 1")
    zh("-1", "负 1"); en("-1", "negative 1")
    zh("a-b", "a 减 b")
    zh("+\\infty", "正 无穷")
    zh("x^{n+1}", "x 的 n 加 1 次方")
    zh("a_{ij}", "a i j")
    zh("a_{n+1}", "a 下标 n 加 1")
    zh("(a+b)^2", "括号 a 加 b 括号的平方"); en("(a+b)^2", "the quantity a plus b, squared")
    zh("\\left(a+b\\right)^2", "括号 a 加 b 括号的平方")
    zh("\\sqrt{2}", "根号 2"); en("\\sqrt[3]{x}", "the cube root of x")
    zh("A^{-1}", "A 的逆"); zh("A^T", "A 的转置"); zh("x^{-1}", "x 的 负 1 次方")
    zh("|x|", "x 的绝对值"); zh("P(A|B)", "P A 给定 B"); en("P(A \\mid B)", "P of A given B")
    zh("\\vec{a}", "向量 a"); zh("\\hat{y}", "y 帽"); en("\\bar{x}", "x bar")
    zh("x \\to 0", "x 趋于 0"); zh("f: X \\to Y", "f，X 到 Y")
    zh("\\sum_{i=1}^{n} a_i", "i 从 1 到 n 求和 a i")
    zh("\\int_a^b f(x)dx", "从 a 到 b 积分 f x d x")
    zh("\\frac{dy}{dx}", "d y d x"); zh("\\frac{\\partial f}{\\partial x}", "偏 f 偏 x")
    zh("90^\\circ", "90 度"); en("90^\\circ", "90 degrees")
    zh("[0,1]", "闭区间 0 到 1"); zh("[0,1)", "左闭右开区间 0 到 1"); zh("(a,b)", "a，b")
    zh("x_1, x_2, \\ldots, x_n", "x 1，x 2，一直到，x n")
    zh("n!", "n 的阶乘"); zh("50\\%", "50%"); zh("3.14", "3.14")
    zh("\\sin^2 x", "sine 平方 x"); zh("\\log_2 n", "log 以 2 为底 n")
    zh("\\lim_{x\\to 0} f(x)", "x 趋于 0 的极限 f x")
    zh("\\binom{n}{k}", "n 选 k"); zh("x^{(i)}", "x 上标 i")
    zh("\\mathrm{ReLU}(x)", "ReLU x"); zh("\\text{速度} = 5", "速度 等于 5")
    zh("\\sqrt{a+b}", "根号下 a 加 b"); zh("\\sqrt{a+b}+c", "根号下 a 加 b，加 c")
    zh("\\frac{a+1}{b}", "分子 a 加 1，分母 b"); en("\\frac{a+1}{b}", "the quantity a plus 1, over b")
    zh("(2x)^2", "括号 2 x 括号的平方"); zh("2x^2", "2 x 的平方")
    zh("(n-1)!", "括号 n 减 1 括号 的阶乘"); zh("a(b+c)", "a 括号 b 加 c"); en("a(b+c)", "a times the quantity b plus c")
    zh("|a+b|", "绝对值 a 加 b"); zh("\\overrightarrow{AB}", "向量 AB")
    zh("α ≤ β", "阿尔法 小于等于 贝塔")
    zh("\\{1,2,3\\}", "集合 1，2，3")

    // 不认识或不完整的写法必须跳过，不能念出残片
    for latex in ["\\foo{x}", "\\frac{a}", "x^", "{", "}", "\\oint f", "x^+", "\\", "", "\\{x \\mid x>0\\}", "(a+b", "a_", "\\sqrt"] {
        zh(latex, nil)
        en(latex, nil)
    }

    // 上限可调
    expect(MathSpeaker.speak("a+b+c", language: .chinese, limits: .init(chineseCharacters: 4)), nil, "超过自定义上限")
    expect(MathSpeaker.speak("a+b+c", language: .chinese, limits: .init(chineseCharacters: 5)), "a 加 b 加 c", "刚好等于上限")
}
