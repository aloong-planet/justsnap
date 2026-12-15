// Capture overlay shared block: the toolbar attached below a confirmed selection. Each page mounts
// it on an element declaring data-shared-block="capture-toolbar"; styles live in capture-overlay.css.
window.CaptureToolbar = (() => {
  const outline = (body) => `<svg class="tb-glyph" viewBox="0 0 24 24">${body}</svg>`;
  const symbol = (name) => `<span class="tb-symbol is-${name}"></span>`;
  // The annotation tools, colours and strings in the app's order and wording.
  const TOOLS = [
    ['rectangle', outline('<rect x="2" y="6" width="20" height="12" rx="2"/>')],
    ['ellipse', outline('<circle cx="12" cy="12" r="10"/>')],
    ['arrow', outline('<path d="M7 7h10v10"/><path d="M7 17 17 7"/>')],
    ['line', outline('<path d="M22 2 2 22"/>')],
    ['pen', outline('<path d="M21.174 6.812a1 1 0 0 0-3.986-3.987L3.842 16.174a2 2 0 0 0-.5.83l-1.321 4.352a.5.5 0 0 0 .623.622l4.353-1.32a2 2 0 0 0 .83-.497z"/><path d="m15 5 4 4"/>')],
    ['mosaic', outline('<path d="M6 3l-3 3M21 18l-3 3M11 3l-8 8M16 3l-13 13M21 3l-18 18M21 8l-13 13M21 13l-8 8"/>')],
    ['blur', '<svg class="tb-glyph is-filled" viewBox="0 -960 960 960"><path d="M120-380q-8 0-14-6t-6-14q0-8 6-14t14-6q8 0 14 6t6 14q0 8-6 14t-14 6Zm0-160q-8 0-14-6t-6-14q0-8 6-14t14-6q8 0 14 6t6 14q0 8-6 14t-14 6Zm120 340q-17 0-28.5-11.5T200-240q0-17 11.5-28.5T240-280q17 0 28.5 11.5T280-240q0 17-11.5 28.5T240-200Zm0-160q-17 0-28.5-11.5T200-400q0-17 11.5-28.5T240-440q17 0 28.5 11.5T280-400q0 17-11.5 28.5T240-360Zm0-160q-17 0-28.5-11.5T200-560q0-17 11.5-28.5T240-600q17 0 28.5 11.5T280-560q0 17-11.5 28.5T240-520Zm0-160q-17 0-28.5-11.5T200-720q0-17 11.5-28.5T240-760q17 0 28.5 11.5T280-720q0 17-11.5 28.5T240-680Zm160 340q-25 0-42.5-17.5T340-400q0-25 17.5-42.5T400-460q25 0 42.5 17.5T460-400q0 25-17.5 42.5T400-340Zm0-160q-25 0-42.5-17.5T340-560q0-25 17.5-42.5T400-620q25 0 42.5 17.5T460-560q0 25-17.5 42.5T400-500Zm0 300q-17 0-28.5-11.5T360-240q0-17 11.5-28.5T400-280q17 0 28.5 11.5T440-240q0 17-11.5 28.5T400-200Zm0-480q-17 0-28.5-11.5T360-720q0-17 11.5-28.5T400-760q17 0 28.5 11.5T440-720q0 17-11.5 28.5T400-680Zm0 580q-8 0-14-6t-6-14q0-8 6-14t14-6q8 0 14 6t6 14q0 8-6 14t-14 6Zm0-720q-8 0-14-6t-6-14q0-8 6-14t14-6q8 0 14 6t6 14q0 8-6 14t-14 6Zm160 480q-25 0-42.5-17.5T500-400q0-25 17.5-42.5T560-460q25 0 42.5 17.5T620-400q0 25-17.5 42.5T560-340Zm0-160q-25 0-42.5-17.5T500-560q0-25 17.5-42.5T560-620q25 0 42.5 17.5T620-560q0 25-17.5 42.5T560-500Zm0 300q-17 0-28.5-11.5T520-240q0-17 11.5-28.5T560-280q17 0 28.5 11.5T600-240q0 17-11.5 28.5T560-200Zm0-480q-17 0-28.5-11.5T520-720q0-17 11.5-28.5T560-760q17 0 28.5 11.5T600-720q0 17-11.5 28.5T560-680Zm0 580q-8 0-14-6t-6-14q0-8 6-14t14-6q8 0 14 6t6 14q0 8-6 14t-14 6Zm0-720q-8 0-14-6t-6-14q0-8 6-14t14-6q8 0 14 6t6 14q0 8-6 14t-14 6Zm160 620q-17 0-28.5-11.5T680-240q0-17 11.5-28.5T720-280q17 0 28.5 11.5T760-240q0 17-11.5 28.5T720-200Zm0-160q-17 0-28.5-11.5T680-400q0-17 11.5-28.5T720-440q17 0 28.5 11.5T760-400q0 17-11.5 28.5T720-360Zm0-160q-17 0-28.5-11.5T680-560q0-17 11.5-28.5T720-600q17 0 28.5 11.5T760-560q0 17-11.5 28.5T720-520Zm0-160q-17 0-28.5-11.5T680-720q0-17 11.5-28.5T720-760q17 0 28.5 11.5T760-720q0 17-11.5 28.5T720-680Zm120 300q-8 0-14-6t-6-14q0-8 6-14t14-6q8 0 14 6t6 14q0 8-6 14t-14 6Zm0-160q-8 0-14-6t-6-14q0-8 6-14t14-6q8 0 14 6t6 14q0 8-6 14t-14 6Z"/></svg>'],
    ['text', outline('<path d="M4 7V4h16v3M9 20h6M12 4v16"/>')],
    ['number', outline('<path d="M3 12a9 9 0 1 0 18 0a9 9 0 1 0 -18 0"/><path d="M10 10l2 -2v8"/>')]
  ];
  const COLORS = [['red', '#e23b3b'], ['orange', '#f59e0b'], ['green', '#22c55e'], ['blue', '#2d84c4'], ['purple', '#7c3aed'], ['black', '#111111'], ['white', '#ffffff']];
  const UNDO = outline('<path d="M9 14 4 9l5-5"/><path d="M4 9h10.5a5.5 5.5 0 0 1 5.5 5.5a5.5 5.5 0 0 1-5.5 5.5H11"/>');
  const REDO = outline('<path d="m15 14 5-5-5-5"/><path d="M20 9H9.5A5.5 5.5 0 0 0 4 14.5A5.5 5.5 0 0 0 9.5 20H13"/>');
  const COPY = {
    zh: { extract: '提取', translate: '翻译', target: '目标语言：', copy: '复制图片', save: '保存图片', cancel: '取消', undo: '撤销', redo: '重做', color: '颜色：', width: '粗细：',
      rectangle: '矩形', ellipse: '椭圆', arrow: '箭头', line: '直线', pen: '画笔', mosaic: '马赛克', blur: '模糊', text: '文字', number: '序号',
      red: '红色', orange: '橙色', green: '绿色', blue: '蓝色', purple: '紫色', black: '黑色', white: '白色' },
    en: { extract: 'Extract', translate: 'Translate', target: 'Target language: ', copy: 'Copy Image', save: 'Save Image', cancel: 'Cancel', undo: 'Undo', redo: 'Redo', color: 'Color: ', width: 'Stroke Width: ',
      rectangle: 'Rectangle', ellipse: 'Ellipse', arrow: 'Arrow', line: 'Line', pen: 'Pen', mosaic: 'Mosaic', blur: 'Blur', text: 'Text', number: 'Number',
      red: 'Red', orange: 'Orange', green: 'Green', blue: 'Blue', purple: 'Purple', black: 'Black', white: 'White' }
  };
  const SEPARATOR = '<span class="tb-separator"></span>';

  const WIDTHS = [1, 2, 3, 4, 5, 6];
  const GAP = 4;
  /** A stroke drawn as thick as it draws on the screen. */
  const stroke = (width) => `<span class="tb-stroke" style="height:${width}px"></span>`;

  /** Puts the open menu under its button, on the toolbar's side away from the selection, or on the other side when
      the screen ends there; kept inside the screen. The toolbar never moves for it. */
  function placeMenu(mount) {
    const menu = mount.querySelector('.tb-menu:not([hidden])');
    if (!menu || mount.hidden) return;
    // The selection is the box that holds the handles. The handles go once an operation starts, so it is remembered.
    mount.selectionBox = document.querySelector('.selection-handle')?.parentElement ?? mount.selectionBox;
    const toolbar = mount.getBoundingClientRect();
    const screen = mount.offsetParent.getBoundingClientRect();
    const selection = mount.selectionBox?.getBoundingClientRect();
    const button = mount.querySelector(`[data-annotation-menu="${menu.dataset.menu}"]`).getBoundingClientRect();
    const needed = GAP + menu.offsetHeight;
    const roomBelow = screen.bottom - toolbar.bottom >= needed, roomAbove = toolbar.top - screen.top >= needed;
    const prefersBelow = !selection || toolbar.top >= selection.bottom;
    const below = prefersBelow ? roomBelow || !roomAbove : !roomAbove && roomBelow;
    const centred = button.left + button.width / 2 - menu.offsetWidth / 2;
    const left = Math.min(Math.max(centred, screen.left + GAP), screen.right - GAP - menu.offsetWidth);
    menu.style.top = below ? `${toolbar.height + GAP}px` : `${-needed}px`;
    menu.style.left = `${Math.round(left - toolbar.left)}px`;
  }

  /** Opens one menu, or none; opening one closes the other. */
  function openMenu(mount, name) {
    mount.querySelectorAll('.tb-menu').forEach((menu) => { menu.hidden = menu.dataset.menu !== name; });
    mount.querySelectorAll('[data-annotation-menu]').forEach((button) => {
      const open = button.dataset.annotationMenu === name;
      button.classList.toggle('is-open', open);
      button.setAttribute('aria-expanded', open);
    });
    placeMenu(mount);
  }

  /** Marks the tool, the colour and the width in use; the two menu buttons show the colour and the width themselves.
      Choosing the tool in use again leaves none selected. */
  function markAnnotation(mount) {
    const { tool, color, width } = mount.annotation;
    const mark = (attribute, value, className) => mount.querySelectorAll(`[data-annotation-${attribute}]`).forEach((button) => {
      const chosen = button.getAttribute(`data-annotation-${attribute}`) === String(value);
      button.classList.toggle(className, chosen);
      button.setAttribute('aria-pressed', chosen);
    });
    mark('tool', tool, 'is-selected');
    mark('color', color, 'is-chosen');
    mark('width', width, 'is-selected');
    const name = (button, label) => { button.title = label; button.setAttribute('aria-label', label); };
    const colourButton = mount.querySelector('[data-annotation-menu="color"]'), widthButton = mount.querySelector('[data-annotation-menu="width"]');
    colourButton.querySelector('.tb-swatch').style.background = COLORS.find(([name]) => name === color)[1];
    widthButton.querySelector('.tb-stroke').style.height = `${width}px`;
    name(colourButton, mount.text.color + mount.text[color]);
    name(widthButton, mount.text.width + width);
  }

  return {
    /** The eight handles of a confirmed selection, appended to its box. */
    handles() {
      return ['nw', 'n', 'ne', 'e', 'se', 's', 'sw', 'w']
        .map((edge) => `<span class="selection-handle ${edge}" data-handle="${edge}"></span>`).join('');
    },
    /** `current` is the operation whose result box is showing; `busy` means a request is running; `unavailable` lists operations that cannot start now.
        `annotation` sets the tool, colour and width in use and whether there is anything to undo or redo; a mount keeps its own between renders.
        `operationsOnly` renders just Extract and the Translate control, for the paste result box's operation row. */
    render(mount, { current = null, busy = false, unavailable = [], language = { short: 'ZH', name: '简体中文' }, locale = 'zh', annotation = null, operationsOnly = false } = {}) {
      const blocked = (kind) => ((busy && current !== kind) || unavailable.includes(kind) ? ' disabled' : '');
      if (operationsOnly) {
        mount.innerHTML = `
      <button class="action-button${current === 'extract' ? ' is-current' : ''}" data-operation="extract"${blocked('extract')}><svg class="icon" viewBox="0 0 24 24"><path d="M4 5h16M4 10h11M4 15h16M4 20h11"/></svg>提取</button>
      <div class="split-action${current === 'translate' ? ' is-current' : ''}">
        <button class="split-action-main" data-operation="translate"${blocked('translate')}><svg class="icon" viewBox="0 0 24 24"><path d="m5 8 4 4m-6 2 6-6 2-3M4 5h8M13 19l4-10 4 10m-6-4h4"/></svg>翻译</button>
        <button class="split-action-menu" data-toolbar-language aria-label="目标语言：${language.name}" title="目标语言：${language.name}"><strong>${language.short}</strong><svg class="icon" viewBox="0 0 24 24"><path d="m7 10 5 5 5-5"/></svg></button>
      </div>`;
        return;
      }
      const text = mount.text = COPY[locale];
      const whenIdle = busy ? ' disabled' : '';
      const openBefore = mount.querySelector('.tb-menu:not([hidden])')?.dataset.menu ?? null;
      mount.annotation = { tool: null, color: 'red', width: 2, canUndo: false, canRedo: false, ...mount.annotation, ...annotation };
      const named = (label) => `aria-label="${label}" title="${label}"`;
      const iconButton = (attributes, label, icon, state = '') => `<button class="tb-button is-icon" ${attributes} ${named(label)}${state}>${icon}</button>`;
      mount.innerHTML = [
        `<button class="tb-button is-label is-operation${current === 'extract' ? ' is-selected' : ''}" data-operation="extract"${blocked('extract')}>${symbol('extract')}${text.extract}</button>`,
        `<span class="tb-split${current === 'translate' ? ' is-selected' : ''}">
          <button class="tb-button is-label is-operation" data-operation="translate"${blocked('translate')}>${symbol('translate')}${text.translate}</button><span class="tb-split-line"></span>
          <button class="tb-button is-language" data-toolbar-language ${named(text.target + language.name)}>${language.short}${symbol('chevron')}</button>
        </span>`,
        SEPARATOR,
        ...TOOLS.map(([tool, icon]) => iconButton(`data-annotation-tool="${tool}"`, text[tool], icon)),
        SEPARATOR,
        `<button class="tb-button is-menu" data-annotation-menu="color" aria-haspopup="true"><span class="tb-swatch"></span>${symbol('chevron')}</button>`,
        `<button class="tb-button is-menu" data-annotation-menu="width" aria-haspopup="true"><span class="tb-stroke-box">${stroke(mount.annotation.width)}</span>${symbol('chevron')}</button>`,
        SEPARATOR,
        iconButton('data-annotation-history="undo"', text.undo, UNDO, mount.annotation.canUndo ? '' : ' disabled'),
        iconButton('data-annotation-history="redo"', text.redo, REDO, mount.annotation.canRedo ? '' : ' disabled'),
        SEPARATOR,
        iconButton('data-toolbar-action="copy"', text.copy, symbol('copy'), whenIdle),
        iconButton('data-toolbar-action="save"', text.save, '<span class="icon-mask icon-save"></span>', whenIdle),
        iconButton('data-toolbar-action="cancel"', text.cancel, symbol('close')),
        `<div class="tb-menu" data-menu="color" hidden>${COLORS.map(([color, hex]) => `<button class="tb-button is-swatch" data-annotation-color="${color}" ${named(text[color])}><span class="tb-swatch" style="background:${hex}"></span></button>`).join('')}</div>`,
        `<div class="tb-menu" data-menu="width" hidden>${WIDTHS.map((width) => `<button class="tb-button is-icon" data-annotation-width="${width}" ${named(text.width + width)}>${stroke(width)}</button>`).join('')}</div>`
      ].join('');
      markAnnotation(mount);
      openMenu(mount, openBefore);
      if (mount.annotationWired) return;
      mount.annotationWired = true;
      // Pages move the toolbar after rendering it.
      new MutationObserver(() => placeMenu(mount)).observe(mount, { attributes: true, attributeFilter: ['style', 'hidden'] });
      window.addEventListener('resize', () => placeMenu(mount));
      mount.addEventListener('click', (event) => {
        const { annotationTool, annotationColor, annotationWidth, annotationMenu } = event.target.closest('button')?.dataset ?? {};
        if (annotationMenu) {
          openMenu(mount, mount.querySelector(`[data-menu="${annotationMenu}"]`).hidden ? annotationMenu : null);
          return;
        }
        if (annotationTool) mount.annotation.tool = mount.annotation.tool === annotationTool ? null : annotationTool;
        else if (annotationColor) mount.annotation.color = annotationColor;
        else if (annotationWidth) mount.annotation.width = Number(annotationWidth);
        markAnnotation(mount);
        openMenu(mount, null);
      });
      // A press outside the toolbar closes the open menu, and so does Escape, which then does nothing else.
      document.addEventListener('pointerdown', (event) => { if (!mount.contains(event.target)) openMenu(mount, null); }, true);
      document.addEventListener('keydown', (event) => {
        if (event.key !== 'Escape' || !mount.querySelector('.tb-menu:not([hidden])')) return;
        event.stopImmediatePropagation();
        openMenu(mount, null);
      }, true);
    }
  };
})();
