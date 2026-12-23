// 公式由 Swift 侧识别好，正文里用 U+E000 序号 U+E001 占位，这里只负责渲染。
const markdown = markdownit({ html: false, breaks: true }).disable(["code", "image"]);

// 样式范围由 Swift 侧用 U+E007 标签 U+E008 … U+E009 标出，标签可以带类名和 CSS，见 LatexStyles.swift。
function applyStyles(html) {
  const open = [];
  return html.replace(/\uE007(\w+)(?:\.(\w+))?(?: ([^\uE008<>"&]*))?\uE008|\uE009/g, (mark, tag, name, css) => {
    if (!tag) return open.length ? `</${open.pop()}>` : "";
    open.push(tag);
    return `<${tag}${name ? ` class="${name}"` : ""}${css ? ` style="${css}"` : ""}>`;
  });
}

function renderDocument(source, maths, { marksErrors, keepsPosition }) {
  const content = document.getElementById("content");
  content.innerHTML = applyStyles(markdown.render(source));

  const walker = document.createTreeWalker(content, NodeFilter.SHOW_TEXT);
  const nodes = [];
  while (walker.nextNode()) {
    if (walker.currentNode.data.includes("")) nodes.push(walker.currentNode);
  }
  for (const node of nodes) {
    const fragment = document.createDocumentFragment();
    node.data.split(/(\d+)/).forEach((part, index) => {
      if (index % 2 === 0) {
        fragment.append(part);
        return;
      }
      const math = maths[Number(part)];
      if (!math) return;
      const span = document.createElement("span");
      katex.render(math.latex, span, {
        displayMode: math.display,
        throwOnError: false,
        errorColor: marksErrors ? "var(--danger)" : "inherit",
        strict: "ignore",
        trust: false,
        maxExpand: 1000,
      });
      fragment.append(span);
    });
    node.replaceWith(fragment);
  }
  if (!keepsPosition) window.scrollTo(0, 0);
  return content.querySelectorAll(".katex").length;
}
