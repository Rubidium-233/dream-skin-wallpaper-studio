(function mountWallpaperStudio(request) {
  const ownerAttribute = "data-ds-wallpaper-studio-owner";
  const owner = Array.from(crypto.getRandomValues(new Uint32Array(4)), (part) => part.toString(16)).join("-");
  let mountedRoot = null;
  const host = document.createElement("div");
  host.id = "dreamskin-wallpaper-studio";
  const shadow = host.attachShadow({ mode: "closed" });
  const sheet = new CSSStyleSheet();
  sheet.replaceSync(`
    :host {
      --ink: #f4f0e9;
      --muted: #bbb2a6;
      --line: #453e36;
      --gold: #eed099;
      --floor: #171512;
      display: inline-flex;
      flex: none;
      align-self: center;
      color-scheme: dark;
      font: 13px/1.5 "Segoe UI", "Microsoft YaHei UI", sans-serif;
      -webkit-app-region: no-drag;
      app-region: no-drag;
    }
    :host([hidden]), [hidden] { display: none !important; }
    :host([data-floating]) {
      position: fixed;
      inset: 7px auto auto 50%;
      transform: translateX(-50%);
      z-index: 2147483000;
    }
    *, *::before, *::after { box-sizing: border-box; }
    button, input { font: inherit; }
    button {
      border: 1px solid var(--line);
      border-radius: 7px;
      color: var(--ink);
      background: #2c2721;
      min-height: 32px;
      padding: 4px 11px;
      white-space: nowrap;
      cursor: pointer;
    }
    button:not(.launcher):hover:not(:disabled):not([aria-disabled="true"]) { background: #3b3329; }
    button:disabled, button[aria-disabled="true"] { opacity: .58; cursor: default; }
    button:focus-visible, input:focus-visible { outline: 2px solid var(--gold); outline-offset: 2px; }
    button.primary { background: var(--gold); border-color: var(--gold); color: #201a13; font-weight: 600; }
    button.primary:hover:not(:disabled):not([aria-disabled="true"]) { background: #ffe2b1; }
    .launcher {
      background: transparent;
      border-color: transparent;
      padding: 4px 10px;
      min-height: 0;
      font-size: 14px;
      line-height: 1;
      color: var(--ds-text, var(--ink));
      -webkit-app-region: no-drag;
      app-region: no-drag;
    }
    .launcher:is(:hover, :focus-visible) {
      background-color: color-mix(in srgb, var(--color-text, currentColor) 5%, transparent);
      outline: none;
    }
    dialog {
      width: min(720px, calc(100% - 28px));
      max-height: calc(100% - 36px);
      max-height: calc(100dvh - 36px);
      padding: 0;
      border: 1px solid #615342;
      border-radius: 13px;
      background: var(--floor);
      color: var(--ink);
      box-shadow: 0 24px 80px #000a;
      overflow: hidden;
      -webkit-app-region: no-drag;
      app-region: no-drag;
    }
    dialog[open] { display: grid; grid-template-rows: auto minmax(0, 1fr) auto auto; }
    dialog::backdrop { background: #0a0807b0; }
    .head, .footer, .toolbar, .row, .group-head { display: flex; align-items: center; gap: 10px; }
    .head { padding: 14px 20px; justify-content: space-between; border-bottom: 1px solid var(--line); }
    .title { font-size: 18px; font-weight: 650; margin: 0; }
    .close { background: transparent; padding: 3px 10px; }
    .body { overflow: auto; overscroll-behavior: contain; padding: 16px 20px 20px; }
    .toolbar, .group-head { justify-content: space-between; flex-wrap: wrap; }
    .heading { font-size: 14px; font-weight: 650; margin: 0; }
    .list { list-style: none; margin: 12px 0 0; padding: 0; display: grid; gap: 7px; }
    .row { background: #221e1a; border: 1px solid var(--line); border-radius: 8px; padding: 9px 11px; }
    .theme-name { min-width: 0; flex: 1; overflow-wrap: anywhere; font-weight: 600; }
    .current { font-size: 12px; color: var(--gold); margin-inline-start: 8px; font-weight: 400; }
    .actions { display: flex; gap: 6px; flex-wrap: wrap; }
    .empty, .hint { color: var(--muted); margin: 6px 0 0; }
    .name-row { display: grid; grid-template-columns: auto minmax(0, 1fr) auto; gap: 10px; align-items: center; margin-bottom: 14px; }
    .name-row input {
      min-width: 0;
      background: #211e1a;
      border: 1px solid var(--line);
      border-radius: 7px;
      color: var(--ink);
      padding: 6px 9px;
    }
    fieldset { border: 0; min-inline-size: 0; margin: 0; padding: 0; }
    .two-col { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 20px; margin-top: 14px; }
    .controls { display: grid; gap: 5px; margin-top: 8px; }
    .range { display: grid; grid-template-columns: 5.5em minmax(0, 1fr) 3.5em; gap: 6px; align-items: center; min-height: 28px; }
    .range input { width: 100%; margin: 0; accent-color: var(--gold); }
    output { text-align: right; color: var(--muted); font-variant-numeric: tabular-nums; }
    .swatches { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 6px; margin-top: 8px; }
    .color { display: flex; align-items: center; gap: 6px; min-height: 28px; }
    .color input { width: 29px; height: 26px; padding: 2px; background: #211e1a; border: 1px solid var(--line); border-radius: 5px; cursor: pointer; }
    .focus-controls { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 12px; }
    .status { background: #231e18; color: var(--gold); margin: 0; overflow-wrap: anywhere; }
    .status:not(:empty) { padding: 8px 20px; border-top: 1px solid var(--line); }
    .status[data-error] { color: #ffc8bb; }
    .footer { justify-content: space-between; padding: 11px 20px; border-top: 1px solid var(--line); }
    .preview {
      position: relative;
      isolation: isolate;
      overflow: hidden;
      display: grid;
      grid-template: 22px 1fr / minmax(62px, 24%) 1fr;
      aspect-ratio: 11 / 4;
      min-height: 160px;
      border: 1px solid var(--preview-line);
      border-radius: 8px;
      background: var(--preview-background);
      color: var(--preview-text);
      font-size: 11px;
      margin: 7px 0 8px;
    }
    .preview canvas { position: absolute; inset: 0; width: 100%; height: 100%; z-index: -1; }
    .sample-menu { grid-column: 1 / -1; padding: 2px 8px; background: color-mix(in srgb, var(--preview-background) var(--opacity-menu), transparent); }
    .sample-side { padding: 8px; color: var(--preview-muted); background: color-mix(in srgb, var(--preview-panel) var(--opacity-sidebar), transparent); }
    .sample-work {
      display: flex;
      flex-direction: column;
      align-items: flex-start;
      gap: 6px;
      padding: 7px 10px;
      background: color-mix(in srgb, var(--preview-background) var(--opacity-workspace), transparent);
    }
    .sample-message, .sample-composer, .sample-dialog { border-radius: 4px; padding: 2px 7px; }
    .sample-message { background: color-mix(in srgb, var(--preview-panelAlt) var(--opacity-message), transparent); }
    .sample-dialog {
      align-self: flex-end;
      background: color-mix(in srgb, var(--preview-panel) var(--opacity-dialog), transparent);
      color: var(--preview-accentAlt);
      border: 1px solid var(--preview-secondary);
      border-inline-start: 3px solid var(--preview-highlight);
    }
    .sample-composer {
      align-self: stretch;
      margin-top: auto;
      color: var(--preview-muted);
      background: color-mix(in srgb, var(--preview-panel) var(--opacity-composer), transparent);
      border: 1px solid var(--preview-line);
    }
    .sample-menu strong { color: var(--preview-accent); }
    @media (max-width: 540px) {
      .two-col, .focus-controls { grid-template-columns: 1fr; gap: 8px; }
      .head, .body, .footer, .status:not(:empty) { padding-inline: 12px; }
      .row { flex-wrap: wrap; }
      .row .actions { margin-inline-start: auto; }
    }
    @media (max-width: 355px) {
      .name-row { grid-template-columns: auto 1fr; }
      .name-row button { grid-column: 2; justify-self: start; }
      .footer { flex-wrap: wrap; }
    }
  `);
  shadow.adoptedStyleSheets = [sheet];

  const colors = {
    background: ["工作区底色", "#0d0d0e"], panel: ["面板底色", "#171513"], panelAlt: ["消息底色", "#211d18"],
    accent: ["强调色", "#c8a55a"], accentAlt: ["亮强调色", "#e3c27a"], secondary: ["辅助色", "#74352e"],
    highlight: ["高亮色", "#8a2f27"], text: ["正文", "#f3ead7"], muted: ["次要文字", "#b5a386"],
    line: ["分隔线", "#a39074"],
  };
  const regions = {
    sidebar: ["侧边栏", 84], workspace: ["工作区", 16], menu: ["菜单栏", 88],
    composer: ["输入框", 70], message: ["消息区", 46], dialog: ["弹窗", 90],
  };
  const defaultValues = (fields) => Object.fromEntries(Object.entries(fields).map(([key, [, value]]) => [key, value]));
  const newStyle = () => ({ colors: defaultValues(colors), opacity: defaultValues(regions), focusX: 50, focusY: 50 });
  const imageTypes = ["image/png", "image/jpeg", "image/webp"];
  const mountSelector = '[data-app-shell-frame="true"][data-app-shell-application-menu-bar="true"] > :has(> [role="menubar"])';
  const isActive = () => document.documentElement?.getAttribute("data-dream-skin") === "active";

  function element(tag, className, text) {
    const node = document.createElement(tag);
    if (className) node.className = className;
    if (text) node.textContent = text;
    return node;
  }

  function button(text, className, action) {
    const node = element("button", className, text);
    node.type = "button";
    node.addEventListener("click", (event) => {
      if (event.isTrusted && isActive() && !disposed) action();
    });
    return node;
  }

  let disposed = false;
  let busy = false;
  let editorOpen = false;
  let draft = null;
  let activeThemeId = null;
  let themes = [];

  const launcher = button("壁纸", "launcher", openStudio);
  launcher.setAttribute("aria-haspopup", "dialog");
  launcher.setAttribute("aria-expanded", "false");
  launcher.setAttribute("aria-controls", "wallpaper-dialog");
  const dialog = element("dialog");
  dialog.id = "wallpaper-dialog";
  dialog.setAttribute("aria-labelledby", "wallpaper-title");
  dialog.addEventListener("close", () => {
    if (!dialog.open) launcher.setAttribute("aria-expanded", "false");
  });
  dialog.addEventListener("keydown", (event) => event.stopPropagation());

  const head = element("header", "head");
  const title = element("h2", "title", "壁纸");
  title.id = "wallpaper-title";
  const close = button("关闭", "close", () => dialog.close());
  head.append(title, close);

  const body = element("div", "body");
  const library = element("section");
  const toolbar = element("div", "toolbar");
  const libraryHeading = element("h3", "heading", "壁纸库");
  libraryHeading.tabIndex = -1;
  const fileInput = element("input");
  fileInput.type = "file";
  fileInput.accept = imageTypes.join(",");
  fileInput.hidden = true;
  fileInput.addEventListener("change", (event) => {
    if (!event.isTrusted || !dialog.open || !isActive()) return;
    const file = fileInput.files[0];
    fileInput.value = "";
    if (file) importImage(file);
  });
  const importButton = button("导入图片", "primary", () => fileInput.click());
  toolbar.append(libraryHeading, importButton);
  const imageHint = element("p", "hint", "PNG、JPEG 或 WebP，最大 10 MiB。");
  const list = element("ul", "list");
  const empty = element("p", "empty", "壁纸库中还没有壁纸。");
  library.append(toolbar, imageHint, list, empty, fileInput);

  const editor = element("fieldset");
  editor.hidden = true;
  const nameRow = element("div", "name-row");
  const nameLabel = element("label", "", "壁纸名称");
  const nameInput = element("input");
  nameInput.id = "wallpaper-name";
  nameInput.type = "text";
  nameInput.maxLength = 80;
  nameLabel.htmlFor = nameInput.id;
  const replaceImage = button("换图片", "", () => fileInput.click());
  nameRow.append(nameLabel, nameInput, replaceImage);

  const previewLabel = element("h3", "heading", "样式预览");
  const preview = element("div", "preview");
  preview.setAttribute("aria-hidden", "true");
  const canvas = element("canvas");
  canvas.width = 660;
  canvas.height = 240;
  const menuSample = element("div", "sample-menu");
  menuSample.append(element("strong", "", "菜单栏"));
  const sampleWorkspace = element("div", "sample-work");
  sampleWorkspace.append(
    element("span", "", "工作区"),
    element("span", "sample-message", "消息区"),
    element("span", "sample-dialog", "弹窗"),
    element("span", "sample-composer", "输入框"),
  );
  preview.append(canvas, menuSample, element("div", "sample-side", "侧边栏"), sampleWorkspace);

  const focusControls = element("div", "focus-controls");
  const layout = element("div", "two-col");
  const regionGroup = element("section");
  const regionTitle = element("h3", "heading", "区域不透明度");
  const opacityControls = element("div", "controls");
  regionGroup.append(regionTitle, opacityControls);
  const paletteGroup = element("section");
  const paletteHead = element("div", "group-head");
  const paletteTitle = element("h3", "heading", "界面颜色");
  const paletteButton = button("从图片取色", "", () => {
    if (!draft?.bitmap) return;
    draft.style.colors = extractPalette(draft.bitmap);
    updateColorControls();
    repaint();
    setStatus("已从图片提取配色。");
  });
  paletteHead.append(paletteTitle, paletteButton);
  const swatches = element("div", "swatches");
  paletteGroup.append(paletteHead, swatches);
  layout.append(regionGroup, paletteGroup);

  function rangeControl(key, label, section) {
    const row = element("label", "range");
    const input = element("input");
    const output = element("output");
    input.type = "range";
    input.id = `wallpaper-${key}`;
    input.min = 0;
    input.max = 100;
    input.step = 1;
    input.setAttribute("aria-label", label);
    output.htmlFor = input.id;
    output.setAttribute("aria-hidden", "true");
    const show = (value) => {
      input.value = value;
      input.setAttribute("aria-valuetext", `${value}%`);
      output.textContent = `${value}%`;
    };
    input.addEventListener("input", (event) => {
      if (!event.isTrusted || !draft) return;
      const value = Number(input.value);
      const values = section === "opacity" ? draft.style.opacity : draft.style;
      values[key] = value;
      show(value);
      repaint();
    });
    row.append(element("span", "", label), input, output);
    return { row, show };
  }

  const opacityInputs = Object.entries(regions).map(([key, [label]]) => {
    const control = rangeControl(key, label, "opacity");
    opacityControls.append(control.row);
    return [key, control];
  });
  const focusInputs = [["focusX", "水平焦点"], ["focusY", "垂直焦点"]].map(([key, label]) => {
    const control = rangeControl(key, label, "focus");
    focusControls.append(control.row);
    return [key, control];
  });
  const colorInputs = Object.entries(colors).map(([key, [label]]) => {
    const row = element("label", "color");
    const input = element("input");
    input.type = "color";
    input.addEventListener("input", (event) => {
      if (!event.isTrusted || !draft) return;
      draft.style.colors[key] = input.value;
      repaint();
    });
    row.append(input, element("span", "", label));
    swatches.append(row);
    return [key, input];
  });
  editor.append(nameRow, previewLabel, preview, focusControls, layout);
  body.append(library, editor);

  const status = element("p", "status");
  status.setAttribute("role", "status");
  status.setAttribute("aria-atomic", "true");
  const footer = element("footer", "footer");
  const back = button("返回壁纸库", "", () => {
    replaceDraft(null);
    showEditor(false);
    setStatus("");
  });
  const saveActions = element("div", "actions");
  const save = button("保存到库", "", () => saveWallpaper(false));
  const saveApply = button("保存并应用", "primary", () => saveWallpaper(true));
  saveActions.append(save, saveApply);
  footer.append(back, saveActions);
  footer.hidden = true;
  dialog.append(head, body, status, footer);
  shadow.append(launcher, dialog);

  function setStatus(message, error = false) {
    if (disposed) return;
    status.textContent = message;
    status.toggleAttribute("data-error", error);
  }

  function lockControls() {
    importButton.disabled = busy;
    editor.disabled = busy;
    back.disabled = busy;
    save.disabled = busy;
    saveApply.disabled = busy;
    for (const choice of list.querySelectorAll("button")) choice.disabled = busy;
  }

  async function run(message, action) {
    if (busy || disposed || !isActive()) return;
    busy = true;
    setStatus(message);
    lockControls();
    try {
      await action();
    } catch (error) {
      setStatus(error?.message || "操作失败，请重试。", true);
    } finally {
      busy = false;
      if (!disposed) lockControls();
    }
  }

  function renderLibrary() {
    list.replaceChildren();
    empty.hidden = themes.length > 0;
    for (const theme of themes) {
      const row = element("li", "row");
      const name = element("div", "theme-name", theme.name);
      const actions = element("div", "actions");
      const current = theme.id === activeThemeId;
      const apply = button("应用", "primary", () => {
        if (theme.id !== activeThemeId) applyTheme(theme);
      });
      apply.setAttribute("aria-label", `应用 ${theme.name}`);
      if (current) {
        name.append(element("span", "current", "使用中"));
        apply.setAttribute("aria-disabled", "true");
      }
      const copy = button("编辑副本", "", () => editTheme(theme));
      copy.setAttribute("aria-label", `编辑 ${theme.name} 的副本`);
      actions.append(apply, copy);
      row.append(name, actions);
      list.append(row);
    }
    lockControls();
  }

  function openStudio() {
    if (dialog.open) return;
    dialog.showModal();
    launcher.setAttribute("aria-expanded", "true");
    (editorOpen ? nameInput : libraryHeading).focus();
    if (editorOpen || busy) return;
    run("正在读取壁纸库…", async () => {
      const libraryState = await request("list", {});
      if (disposed) return;
      themes = libraryState.themes;
      activeThemeId = libraryState.activeThemeId;
      renderLibrary();
      setStatus("");
    });
  }

  function showEditor(show) {
    editorOpen = show;
    library.hidden = show;
    editor.hidden = !show;
    footer.hidden = !show;
    title.textContent = show ? (draft.key ? "编辑壁纸副本" : "新建壁纸") : "壁纸";
    body.scrollTop = 0;
    if (dialog.open) {
      // An operation can temporarily disable the editor while switching views.
      requestAnimationFrame(() => {
        if (dialog.open && editorOpen === show) (show ? nameInput : libraryHeading).focus();
      });
    }
  }

  function replaceDraft(value) {
    draft?.bitmap?.close();
    draft = value;
    if (draft) {
      nameInput.value = draft.name;
      for (const [key, control] of opacityInputs) control.show(draft.style.opacity[key]);
      for (const [key, control] of focusInputs) control.show(draft.style[key]);
      updateColorControls();
      repaint();
    } else {
      nameInput.value = "";
      canvas.getContext("2d").clearRect(0, 0, canvas.width, canvas.height);
    }
  }

  function updateColorControls() {
    for (const [key, input] of colorInputs) input.value = draft.style.colors[key];
    paletteButton.disabled = !draft.bitmap;
  }

  function repaint() {
    if (!draft) return;
    const { style, bitmap } = draft;
    for (const [key, value] of Object.entries(style.colors)) preview.style.setProperty(`--preview-${key}`, value);
    for (const [key, value] of Object.entries(style.opacity)) preview.style.setProperty(`--opacity-${key}`, `${value}%`);
    const context = canvas.getContext("2d");
    context.clearRect(0, 0, canvas.width, canvas.height);
    if (!bitmap) return;
    const scale = Math.max(canvas.width / bitmap.width, canvas.height / bitmap.height);
    const width = bitmap.width * scale;
    const height = bitmap.height * scale;
    const x = (canvas.width - width) * style.focusX / 100;
    const y = (canvas.height - height) * style.focusY / 100;
    context.drawImage(bitmap, x, y, width, height);
  }

  function extractPalette(bitmap) {
    const sample = element("canvas");
    sample.width = 36;
    sample.height = 36;
    const context = sample.getContext("2d", { willReadFrequently: true });
    context.drawImage(bitmap, 0, 0, sample.width, sample.height);
    const pixels = context.getImageData(0, 0, sample.width, sample.height).data;
    const groups = new Map();
    for (let index = 0; index < pixels.length; index += 4) {
      if (pixels[index + 3] < 160) continue;
      const r = pixels[index];
      const g = pixels[index + 1];
      const b = pixels[index + 2];
      const max = Math.max(r, g, b);
      const min = Math.min(r, g, b);
      if (max < 24 || min > 237) continue;
      const key = (r >> 5) * 64 + (g >> 5) * 8 + (b >> 5);
      const group = groups.get(key) || { sum: [0, 0, 0], count: 0, weight: 0 };
      group.sum[0] += r;
      group.sum[1] += g;
      group.sum[2] += b;
      group.count += 1;
      group.weight += 0.2 + (max - min) / 255;
      groups.set(key, group);
    }
    const pick = [...groups.values()].sort((a, b) => b.weight - a.weight)[0];
    if (!pick) return defaultValues(colors);
    const shade = pick.sum.map((value) => value / pick.count);
    const tint = (base, amount) => "#" + shade.map((value) =>
      Math.round(base * (1 - amount) + value * amount).toString(16).padStart(2, "0"),
    ).join("");
    return {
      background: tint(11, 0.06), panel: tint(18, 0.10), panelAlt: tint(23, 0.15),
      accent: tint(229, 0.64), accentAlt: tint(250, 0.37), secondary: tint(49, 0.46),
      highlight: tint(105, 0.62), text: tint(250, 0.09), muted: tint(190, 0.24), line: tint(131, 0.27),
    };
  }

  async function importImage(file) {
    await run("正在读取图片并提取配色…", async () => {
      if (file.size === 0 || file.size > 10 * 1024 * 1024) throw new Error("请选择大小不超过 10 MiB 的图片。");
      const bytes = new Uint8Array(await file.slice(0, 12).arrayBuffer());
      const matches = (offset, signature) => signature.every((byte, index) => bytes[offset + index] === byte);
      let type;
      if (matches(0, [137, 80, 78, 71, 13, 10, 26, 10])) type = "image/png";
      else if (matches(0, [255, 216, 255])) type = "image/jpeg";
      else if (matches(0, [82, 73, 70, 70]) && matches(8, [87, 69, 66, 80])) type = "image/webp";
      else throw new Error("请选择 PNG、JPEG 或 WebP 图片。");
      const bitmap = await decodeImage(file);
      if (disposed) {
        bitmap.close();
        return;
      }
      const style = draft?.style || newStyle();
      const name = (editorOpen ? nameInput.value : file.name.replace(/\.[^.]+$/, "")).slice(0, 80);
      try {
        if (!editorOpen) style.colors = extractPalette(bitmap);
        replaceDraft({ name, file, type, bitmap, style });
      } catch (error) {
        bitmap.close();
        throw error;
      }
      showEditor(true);
      setStatus("");
    });
  }

  async function decodeImage(blob) {
    try {
      return await createImageBitmap(blob);
    } catch {
      throw new Error("无法读取这张图片，请选择其他图片。");
    }
  }

  async function editTheme(theme) {
    await run("正在打开壁纸副本…", async () => {
      const detail = await request("details", { key: theme.key });
      if (disposed) return;
      const bytes = typeof Uint8Array.fromBase64 === "function"
        ? Uint8Array.fromBase64(detail.image.data)
        : Uint8Array.from(atob(detail.image.data), (character) => character.charCodeAt(0));
      const blob = new Blob([bytes], { type: detail.image.type });
      const bitmap = await decodeImage(blob);
      if (disposed) {
        bitmap.close();
        return;
      }
      const suffix = " · 副本";
      const name = detail.name.slice(0, 80 - suffix.length) + suffix;
      replaceDraft({ name, key: theme.key, style: detail.style, bitmap });
      showEditor(true);
      setStatus("");
    });
  }

  async function reportApplied(theme, saved) {
    activeThemeId = theme.id;
    renderLibrary();
    setStatus(`正在切换到「${theme.name}」…`);
    for (let attempt = 0; attempt < 28 && !disposed; attempt += 1) {
      if (document.documentElement?.getAttribute("data-dream-theme-id") === theme.id) {
        setStatus(saved ? `已保存并应用「${theme.name}」。` : `已应用「${theme.name}」。`);
        return;
      }
      await new Promise((resolve) => setTimeout(resolve, 150));
    }
    setStatus(`已选用「${theme.name}」，等待窗口更新。`);
  }

  async function applyTheme(theme) {
    await run(`正在应用「${theme.name}」…`, async () => {
      const result = await request("apply", { key: theme.key });
      if (!disposed) await reportApplied(result, false);
    });
  }

  function encodeImage(file) {
    return new Promise((resolve, reject) => {
      const reader = new FileReader();
      reader.addEventListener("load", () => resolve(String(reader.result).split(",")[1]), { once: true });
      reader.addEventListener("error", () => reject(new Error("无法读取所选图片。")), { once: true });
      reader.readAsDataURL(file);
    });
  }

  async function saveWallpaper(apply) {
    if (!draft) return;
    const name = nameInput.value.trim();
    if (!name) {
      setStatus("请输入壁纸名称。", true);
      nameInput.focus();
      return;
    }
    await run(apply ? "正在保存并应用壁纸…" : "正在保存壁纸…", async () => {
      const args = { name, style: draft.style, apply };
      if (draft.key) args.key = draft.key;
      else args.image = { type: draft.type, data: await encodeImage(draft.file) };
      if (disposed) return;
      const result = await request("save", args);
      if (disposed) return;
      themes = [result, ...themes.filter((theme) => theme.key !== result.key)];
      replaceDraft(null);
      showEditor(false);
      if (result.applied) await reportApplied(result, true);
      else {
        renderLibrary();
        const message = `已将「${result.name}」保存到壁纸库。`;
        setStatus(result.warning ? `${message} ${result.warning}` : message, Boolean(result.warning));
      }
    });
  }

  let menuBar = null;
  function matchLauncherToMenu() {
    launcher.removeAttribute("style");
    host.style.removeProperty("margin-inline-start");
    const reference = menuBar && [...menuBar.querySelectorAll(':scope > button[role="menuitem"]')]
      .findLast((button) => button.getBoundingClientRect().width > 0);
    if (!reference) return;

    const appearance = getComputedStyle(reference);
    for (const property of [
      "font-family", "font-size", "font-weight", "line-height", "letter-spacing",
      "padding", "border-width", "border-radius",
    ]) {
      launcher.style.setProperty(property, appearance.getPropertyValue(property));
    }
    // Match the gap between menu items while keeping the launcher outside the native menu.
    const layout = getComputedStyle(menuBar);
    const gap = layout.columnGap === "normal" ? "0px" : layout.columnGap;
    host.style.setProperty("margin-inline-start", `calc(${gap} - ${layout.paddingInlineEnd})`);
  }

  function syncMount() {
    if (disposed) return;
    const root = document.documentElement;
    if (!root) return;
    if (!mountedRoot) {
      mountedRoot = root;
      mountedRoot.setAttribute(ownerAttribute, owner);
      document.getElementById(host.id)?.remove();
    } else if (mountedRoot !== root || mountedRoot.getAttribute(ownerAttribute) !== owner) {
      dispose();
      return;
    }
    if (!isActive()) {
      if (dialog.open) dialog.close();
      host.hidden = true;
      return;
    }
    host.hidden = false;
    if (menuBar?.isConnected && host.parentElement === menuBar.parentElement &&
        host.previousElementSibling === menuBar) return;
    const shell = document.querySelector(mountSelector);
    menuBar = shell?.querySelector(':scope > [role="menubar"]') || null;
    matchLauncherToMenu();
    if (menuBar) {
      host.removeAttribute("data-floating");
      menuBar.after(host);
    } else if (document.body) {
      host.setAttribute("data-floating", "");
      if (host.parentElement !== document.body) document.body.append(host);
    }
  }
  const observer = new MutationObserver(syncMount);
  observer.observe(document, {
    childList: true, subtree: true, attributes: true,
    attributeFilter: ["data-dream-skin", ownerAttribute],
  });
  const resize = new ResizeObserver(([entry]) => {
    if (entry.contentRect.width <= 0 || entry.contentRect.height <= 0) return;
    const ratio = Math.min(devicePixelRatio, 2);
    canvas.width = Math.round(entry.contentRect.width * ratio);
    canvas.height = Math.round(entry.contentRect.height * ratio);
    repaint();
  });
  resize.observe(preview);
  syncMount();
  function dispose() {
    if (disposed) return;
    disposed = true;
    observer.disconnect();
    resize.disconnect();
    if (dialog.open) dialog.close();
    replaceDraft(null);
    host.remove();
    if (mountedRoot?.getAttribute(ownerAttribute) === owner) mountedRoot.removeAttribute(ownerAttribute);
  }
  return dispose;
})

