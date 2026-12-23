// 公式由 Swift 侧识别好，正文里用 U+E000 序号 U+E001 占位，这里只负责渲染。
const markdown = markdownit({ html: false, breaks: true }).disable(["code", "image"]);

function renderDocument(source, maths) {
  const content = document.getElementById("content");
  content.innerHTML = markdown.render(source);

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
        errorColor: "inherit",
        strict: "ignore",
        trust: false,
        maxExpand: 1000,
      });
      fragment.append(span);
    });
    node.replaceWith(fragment);
  }
  window.scrollTo(0, 0);
  return content.querySelectorAll(".katex").length;
}
