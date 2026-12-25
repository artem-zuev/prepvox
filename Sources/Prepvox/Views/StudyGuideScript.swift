enum StudyGuideScript {
    static let source = """
    const post = message => webkit.messageHandlers.reader.postMessage(message);
    const versions = new Map();
    let selectionReported = false;

    const lastSelectedText = range => {
      const root = range.commonAncestorContainer;
      const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
      let last = null;
      for (let node = root.nodeType === Node.TEXT_NODE ? root : walker.nextNode(); node; node = walker.nextNode()) {
        if (!range.intersectsNode(node)) continue;
        const start = node === range.startContainer ? range.startOffset : 0;
        const text = node.data.slice(start, node === range.endContainer ? range.endOffset : node.length);
        if (text.trim()) last = {node, start, end: start + text.trimEnd().length};
      }
      return last;
    };

    const selectedPlace = () => {
      const selection = getSelection();
      const last = selection.rangeCount && !selection.isCollapsed ? lastSelectedText(selection.getRangeAt(0)) : null;
      const owner = last?.node.parentElement.closest('aside, [data-block]');
      if (!owner || (owner.tagName === 'ASIDE' && !owner.classList.contains('ready'))) return null;
      const range = document.createRange();
      range.setStart(last.node, last.start);
      range.setEnd(last.node, last.end);
      const rect = [...range.getClientRects()].at(-1);
      if (!rect) return null;
      return {
        text: selection.toString().trim(),
        block: Number(owner.dataset.block),
        explanation: owner.dataset.id,
        x: (rect.right - visualViewport.offsetLeft) * visualViewport.scale,
        y: (rect.bottom - visualViewport.offsetTop) * visualViewport.scale,
      };
    };

    const reportSelection = () => {
      const place = selectedPlace();
      if (place || selectionReported) post({type: 'selection', ...place});
      selectionReported = place !== null;
    };

    const element = (tag, className, text) => {
      const created = document.createElement(tag);
      created.className = className;
      created.textContent = text;
      return created;
    };

    const fill = (aside, entry) => {
      aside.className = entry.state;
      aside.dataset.id = entry.id;
      aside.dataset.block = entry.block;
      const text = element('div', 'text', entry.text ?? '');
      if (entry.html) text.innerHTML = entry.html;
      const buttons = element('footer', '', '');
      for (const {action, title} of entry.buttons) {
        const button = element('button', '', title);
        button.dataset.action = action;
        buttons.append(button);
      }
      aside.replaceChildren(element('p', 'prompt', entry.prompt), element('p', 'about', entry.about), text, buttons);
    };

    const showExplanations = entries => {
      const current = new Map(entries.map(entry => [entry.id, JSON.stringify(entry)]));
      const anchor = [...document.body.children].find(child => {
        const {top, bottom} = child.getBoundingClientRect();
        const {id} = child.dataset;
        const isStable = child.tagName !== 'ASIDE' || (current.has(id) && current.get(id) === versions.get(id));
        return bottom > 0 && top < innerHeight && isStable;
      });
      const top = anchor?.getBoundingClientRect().top;

      const asides = new Map([...document.querySelectorAll('aside')].map(aside => [aside.dataset.id, aside]));
      for (const [id, aside] of asides) if (!current.has(id)) aside.remove();
      const tails = new Map();
      for (const entry of entries) {
        const aside = asides.get(entry.id) ?? document.createElement('aside');
        const version = current.get(entry.id);
        if (versions.get(entry.id) !== version) fill(aside, entry);
        versions.set(entry.id, version);
        const previous = tails.get(entry.block) ?? document.querySelector(`div[data-block="${entry.block}"]`);
        if (previous.nextElementSibling !== aside) previous.after(aside);
        tails.set(entry.block, aside);
      }

      if (anchor) scrollBy(0, anchor.getBoundingClientRect().top - top);
      reportSelection();
    };

    document.addEventListener('selectionchange', reportSelection);
    document.addEventListener('scroll', reportSelection, {capture: true, passive: true});
    window.addEventListener('resize', reportSelection);
    visualViewport.addEventListener('scroll', reportSelection);
    visualViewport.addEventListener('resize', reportSelection);
    document.addEventListener('click', event => {
      const button = event.target.closest('button[data-action]');
      if (button) post({type: button.dataset.action, id: button.closest('aside').dataset.id});
    });
    """
}
