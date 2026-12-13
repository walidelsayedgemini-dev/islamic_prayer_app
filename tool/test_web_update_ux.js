const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');

class FakeEventTarget {
  constructor() {
    this.listeners = new Map();
  }

  addEventListener(type, listener) {
    const listeners = this.listeners.get(type) || [];
    listeners.push(listener);
    this.listeners.set(type, listeners);
  }

  dispatchEvent(event) {
    for (const listener of this.listeners.get(event.type) || []) {
      listener(event);
    }
  }
}

class FakeElement extends FakeEventTarget {
  constructor(tagName) {
    super();
    this.tagName = tagName.toUpperCase();
    this.children = [];
    this.attributes = new Map();
    this.style = {cssText: ''};
    this.hidden = false;
    this.textContent = '';
    this.id = '';
    this.type = '';
    this.className = '';
    this.dir = '';
    this.focused = false;
  }

  appendChild(child) {
    this.children.push(child);
    return child;
  }

  setAttribute(name, value) {
    this.attributes.set(name, String(value));
  }

  getAttribute(name) {
    return this.attributes.get(name);
  }

  focus() {
    this.focused = true;
  }

  querySelector(selector) {
    const wantedId = selector.startsWith('#') ? selector.slice(1) : null;
    const wantedTag = wantedId ? null : selector.toUpperCase();
    if ((wantedId && this.id === wantedId) ||
        (wantedTag && this.tagName === wantedTag)) {
      return this;
    }
    for (const child of this.children) {
      const found = child.querySelector(selector);
      if (found) return found;
    }
    return null;
  }

  querySelectorAll(selector) {
    const matches = [];
    const wantedTag = selector.toUpperCase();
    if (this.tagName === wantedTag) matches.push(this);
    for (const child of this.children) matches.push(...child.querySelectorAll(selector));
    return matches;
  }
}

class FakeDocument {
  constructor() {
    this.body = new FakeElement('body');
  }

  createElement(tagName) {
    return new FakeElement(tagName);
  }
}

class FakeStorage {
  constructor() {
    this.values = new Map();
    this.writes = [];
  }

  getItem(key) {
    return this.values.has(key) ? this.values.get(key) : null;
  }

  setItem(key, value) {
    this.writes.push([key, value]);
    this.values.set(key, String(value));
  }
}

class FakeWorker extends FakeEventTarget {
  constructor(scriptURL) {
    super();
    this.scriptURL = scriptURL;
    this.state = 'installing';
    this.messages = [];
  }

  postMessage(message) {
    this.messages.push(message);
  }
}

class FakeRegistration extends FakeEventTarget {
  constructor(worker) {
    super();
    this.waiting = worker;
    this.installing = null;
    this.scope = 'https://example.test/';
    this.updateCalls = 0;
  }

  update() {
    this.updateCalls += 1;
    return Promise.resolve();
  }
}

function loadBootstrap() {
  const source = fs.readFileSync('web/flutter_bootstrap.js', 'utf8')
      .replace('{{flutter_js}}', '')
      .replace('{{flutter_build_config}}', '');
  const context = {
    console,
    globalThis: null,
    navigator: {},
    document: new FakeDocument(),
    sessionStorage: new FakeStorage(),
    location: {origin: 'https://example.test', reload() {}},
    _flutter: {loader: {load() {}}},
  };
  context.globalThis = context;
  vm.runInNewContext(source, context, {filename: 'flutter_bootstrap.js'});
  return context;
}

function setup() {
  const context = loadBootstrap();
  const document = new FakeDocument();
  const storage = new FakeStorage();
  const worker = new FakeWorker('https://example.test/offline-worker.js?v=two');
  const registration = new FakeRegistration(worker);
  const serviceWorker = new FakeEventTarget();
  serviceWorker.controller = {id: 'current'};
  serviceWorker.register = () => Promise.resolve(registration);
  const navigator = {serviceWorker};
  let reloads = 0;
  const audioBridge = {isAudioPlaying: () => false};
  const controller = context.__firdawsWebUpdate.makeController({
    document,
    navigator,
    location: {origin: 'https://example.test', reload() { reloads += 1; }},
    sessionStorage: storage,
    audioBridge,
  });
  controller.start();
  controller.bindRegistration(registration);
  return {context, document, storage, worker, registration, serviceWorker,
    audioBridge, controller, get reloads() { return reloads; }};
}

function click(document, id) {
  const element = document.body.querySelector(`#${id}`);
  assert.ok(element, `expected #${id}`);
  element.dispatchEvent({type: 'click'});
  return element;
}

async function main() {
  {
    const {context, document, registration} = setup();
    assert.equal(registration.updateCalls, 1);
    const notice = document.body.querySelector('#app-update');
    assert.ok(notice);
    assert.equal(notice.hidden, false);
    assert.equal(notice.dir, 'rtl');
    // Action elements are real buttons, so browser Enter/Space activation is
    // provided by the platform keyboard semantics rather than a custom key trap.
    const buttons = notice.querySelectorAll('button');
    assert.equal(buttons.length, 3);
    assert.ok(buttons.every((button) => button.type === 'button'));
    click(document, 'app-update-whats-new');
    const changelog = document.body.querySelector('#app-update-changelog');
    assert.equal(changelog.hidden, false);
    const entries = Array.from(context.__firdawsWebUpdate.CHANGELOG);
    assert.deepEqual(changelog.children.map((entry) => entry.textContent), entries);
    assert.equal(
      document.body.querySelector('#app-update-whats-new').getAttribute('aria-expanded'),
      'true',
    );
    for (const topic of ['محفوظاتي', 'البيانات', 'الذكر', 'التشخيص']) {
      assert.ok(entries.some((entry) => entry.includes(topic)));
    }
  }

  {
    const {document, storage} = setup();
    click(document, 'app-update-later');
    assert.equal(document.body.querySelector('#app-update').hidden, true);
    assert.equal(document.body.querySelector('#app-update-reopen').hidden, false);
    assert.equal(storage.writes.length, 1);
    assert.equal(storage.writes[0][1], 'dismissed');
    click(document, 'app-update-reopen');
    assert.equal(document.body.querySelector('#app-update').hidden, false);
    assert.equal(document.body.querySelector('#app-update-reopen').hidden, true);
  }

  {
    const setupState = setup();
    const {document, worker, serviceWorker, audioBridge, controller} = setupState;
    audioBridge.isAudioPlaying = () => true;
    click(document, 'app-update-now');
    const warning = document.body.querySelector('#app-update-audio-warning');
    assert.ok(warning);
    assert.equal(warning.hidden, false);
    assert.deepEqual(worker.messages, []);
    click(document, 'app-update-cancel');
    assert.equal(warning.hidden, true);
    assert.deepEqual(worker.messages, []);
    click(document, 'app-update-now');
    click(document, 'app-update-confirm');
    assert.deepEqual(worker.messages, ['ACTIVATE_UPDATE']);
    assert.equal(controller.activationRequested, true);
    serviceWorker.dispatchEvent({type: 'controllerchange'});
    serviceWorker.dispatchEvent({type: 'controllerchange'});
    assert.equal(setupState.reloads, 1);
    assert.equal(controller.reloadIssued, true);
  }

  {
    const setupState = setup();
    const {document, registration, worker} = setupState;
    const installing = new FakeWorker('https://example.test/offline-worker.js?v=three');
    registration.installing = installing;
    registration.waiting = null;
    registration.dispatchEvent({type: 'updatefound'});
    registration.waiting = installing;
    installing.state = 'installed';
    installing.dispatchEvent({type: 'statechange'});
    assert.ok(document.body.querySelector('#app-update'));
    assert.equal(setupState.controller.waitingWorker, installing);
    // A controllerchange before explicit confirmation cannot reload.
    setupState.serviceWorker.dispatchEvent({type: 'controllerchange'});
    assert.equal(setupState.reloads, 0);
    assert.deepEqual(worker.messages, []);
  }

  {
    const source = fs.readFileSync('web/flutter_bootstrap.js', 'utf8');
    // The existing Pages check validates this actual registration call.
    assert.equal(
      source.includes("navigator.serviceWorker.register('offline-worker.js'"),
      true,
    );
    assert.equal(source.includes('localStorage.clear'), false);
    assert.equal(source.includes('localStorage.removeItem'), false);
    assert.equal(source.includes('caches.delete'), false);
    assert.equal((source.match(/pageLocation\.reload\(\)/g) || []).length, 1);
  }

  console.log('web update UX tests passed');
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
