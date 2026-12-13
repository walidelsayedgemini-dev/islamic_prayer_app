{{flutter_js}}
{{flutter_build_config}}

// Use the bundled renderer, not a CDN, so a saved app can start offline.
_flutter.loader.load({config: {canvasKitBaseUrl: 'canvaskit/'}});

(function installFirdawsWebUpdate(global) {
  'use strict';

  const UPDATE_MESSAGE = 'تحديث جديد هادئ متاح';
  const UPDATE_VERSION_KEY = 'firdaws:web-update-later:';
  const CHANGELOG = Object.freeze([
    'محفوظاتي: ابحث بين علامات المصحف والمفضلة وافتحها من مكان واحد.',
    'وفّر البيانات بتقليل تحميل الصور الاختيارية أثناء التصفح.',
    'انسخ الآية أو الذكر وشارك النص مع المرجع المتاح.',
    'راجع إصدار التطبيق وحالة الأذونات والتنبيهات من لوحة التشخيص.',
  ]);

  function getSessionStorage(provided) {
    if (provided) return provided;
    try {
      return global.sessionStorage;
    } catch (_) {
      return null;
    }
  }

  function makeController(options = {}) {
    const doc = options.document || global.document;
    const navigator = options.navigator || global.navigator;
    const pageLocation = options.location || global.location;
    const storage = getSessionStorage(options.sessionStorage);
    const reload = options.reload || (() => pageLocation.reload());
    let registration = null;
    let waitingWorker = null;
    let versionKey = null;
    let notice = null;
    let reopen = null;
    let warning = null;
    let activationRequested = false;
    let reloadIssued = false;

    function scopeKey(worker) {
      const scope = registration?.scope || pageLocation?.origin || '';
      // scriptURL is stable for a worker version in this deployment and keeps
      // Later scoped to the current session and waiting worker identity.
      return UPDATE_VERSION_KEY + scope + ':' + (worker?.scriptURL || 'unknown');
    }

    function wasDismissed(key) {
      if (!key) return false;
      try {
        return storage?.getItem(key) === 'dismissed';
      } catch (_) {
        return false;
      }
    }

    function dismiss(key) {
      try {
        storage?.setItem(key, 'dismissed');
      } catch (_) {
        // A privacy mode or unavailable sessionStorage must not block updates.
      }
    }

    function setVisible(element, visible) {
      if (!element) return;
      element.hidden = !visible;
      element.setAttribute('aria-hidden', visible ? 'false' : 'true');
    }

    function createButton(id, label, className, onClick) {
      const button = doc.createElement('button');
      button.id = id;
      button.type = 'button';
      button.className = className;
      button.textContent = label;
      button.addEventListener('click', onClick);
      return button;
    }

    function createNotice() {
      const root = doc.createElement('aside');
      root.id = 'app-update';
      root.dir = 'rtl';
      root.setAttribute('role', 'region');
      root.setAttribute('aria-live', 'polite');
      root.setAttribute('aria-label', 'إشعار تحديث تطبيق الفردوس');
      root.style.cssText = [
        'position:fixed', 'right:16px', 'bottom:88px', 'left:16px',
        'z-index:10000', 'max-width:620px', 'margin:auto', 'padding:16px',
        'border:1px solid #b5cdbf', 'border-radius:18px',
        'background:Canvas', 'color:CanvasText',
        'box-shadow:0 10px 30px rgba(20,45,34,.18)',
        'font:15px/1.6 system-ui,sans-serif',
      ].join(';');

      const title = doc.createElement('strong');
      title.textContent = UPDATE_MESSAGE;
      title.style.cssText = 'display:block;font-size:16px;margin-bottom:2px';
      root.appendChild(title);

      const summary = doc.createElement('p');
      summary.textContent = 'تحسينات صغيرة لتجربة أكثر راحة. يمكنك التحديث الآن أو العودة إليه لاحقًا.';
      summary.style.cssText = 'margin:0 0 8px';
      root.appendChild(summary);

      const changelogButton = createButton(
        'app-update-whats-new',
        'ما الجديد؟',
        'app-update-secondary',
        () => {
          const expanded = changelog.hidden;
          setVisible(changelog, expanded);
          changelogButton.setAttribute('aria-expanded', expanded ? 'true' : 'false');
        },
      );
      changelogButton.setAttribute('aria-expanded', 'false');
      changelogButton.setAttribute('aria-controls', 'app-update-changelog');
      root.appendChild(changelogButton);

      const changelog = doc.createElement('ul');
      changelog.id = 'app-update-changelog';
      changelog.hidden = true;
      changelog.style.cssText = 'margin:8px 0;padding:0 20px 0 0';
      CHANGELOG.forEach((item) => {
        const entry = doc.createElement('li');
        entry.textContent = item;
        changelog.appendChild(entry);
      });
      root.appendChild(changelog);

      const actions = doc.createElement('div');
      actions.style.cssText = 'display:flex;gap:8px;flex-wrap:wrap;margin-top:12px';
      const updateButton = createButton(
        'app-update-now',
        'تحديث الآن',
        'app-update-primary',
        requestUpdate,
      );
      updateButton.style.cssText = 'padding:9px 14px;border:0;border-radius:10px;background:#1f6049;color:#fff;font:inherit;font-weight:700;cursor:pointer';
      const laterButton = createButton(
        'app-update-later',
        'لاحقًا',
        'app-update-secondary',
        () => {
          dismiss(versionKey);
          setVisible(root, false);
          setVisible(reopen, true);
          reopen?.focus();
        },
      );
      laterButton.style.cssText = 'padding:9px 14px;border:1px solid #8aa997;border-radius:10px;background:transparent;color:inherit;font:inherit;cursor:pointer';
      actions.appendChild(updateButton);
      actions.appendChild(laterButton);
      root.appendChild(actions);
      doc.body.appendChild(root);
      notice = root;
      return root;
    }

    function createReopen() {
      const button = createButton(
        'app-update-reopen',
        'فتح إشعار التحديث',
        'app-update-reopen',
        () => {
          setVisible(reopen, false);
          setVisible(notice, true);
          notice?.querySelector('#app-update-now')?.focus();
        },
      );
      button.dir = 'rtl';
      button.setAttribute('aria-label', 'فتح إشعار التحديث الجديد');
      button.style.cssText = [
        'position:fixed', 'right:16px', 'bottom:88px', 'z-index:10000',
        'padding:8px 12px', 'border:1px solid #8aa997', 'border-radius:12px',
        'background:Canvas', 'color:CanvasText',
        'font:14px system-ui,sans-serif', 'cursor:pointer',
      ].join(';');
      doc.body.appendChild(button);
      reopen = button;
      setVisible(reopen, false);
      return button;
    }

    function closeWarning() {
      setVisible(warning, false);
      notice?.querySelector('#app-update-now')?.focus();
    }

    function showAudioWarning() {
      if (warning) {
        setVisible(warning, true);
        warning.querySelector('#app-update-cancel')?.focus();
        return;
      }
      const dialog = doc.createElement('div');
      dialog.id = 'app-update-audio-warning';
      dialog.dir = 'rtl';
      dialog.setAttribute('role', 'alertdialog');
      dialog.setAttribute('aria-modal', 'true');
      dialog.setAttribute('aria-labelledby', 'app-update-audio-warning-title');
      dialog.style.cssText = [
        'position:fixed', 'inset:0', 'z-index:10001', 'display:grid',
        'place-items:center', 'padding:20px', 'background:rgba(10,25,18,.42)',
        'font:15px/1.6 system-ui,sans-serif',
      ].join(';');
      const card = doc.createElement('div');
      card.style.cssText = 'width:min(100%,420px);padding:20px;border-radius:18px;background:Canvas;color:CanvasText;box-shadow:0 14px 38px rgba(0,0,0,.25)';
      const title = doc.createElement('h2');
      title.id = 'app-update-audio-warning-title';
      title.textContent = 'الصوت يعمل الآن';
      title.style.cssText = 'margin:0 0 8px;font-size:18px';
      card.appendChild(title);
      const message = doc.createElement('p');
      message.textContent = 'سيعيد التحديث تشغيل التطبيق وقد يوقف الصوت مؤقتًا. هل تريد المتابعة؟';
      message.style.cssText = 'margin:0 0 14px';
      card.appendChild(message);
      const actions = doc.createElement('div');
      actions.style.cssText = 'display:flex;gap:8px;flex-wrap:wrap';
      const cancel = createButton('app-update-cancel', 'إلغاء', 'app-update-secondary', closeWarning);
      const confirm = createButton('app-update-confirm', 'متابعة التحديث', 'app-update-primary', () => {
        closeWarning();
        activateUpdate();
      });
      actions.appendChild(cancel);
      actions.appendChild(confirm);
      card.appendChild(actions);
      dialog.appendChild(card);
      doc.body.appendChild(dialog);
      warning = dialog;
      cancel.focus();
    }

    function isAudioPlaying() {
      try {
        const audioBridge = options.audioBridge ||
            global.firdawsWebUpdateAudioBridge || null;
        return Boolean(audioBridge &&
            typeof audioBridge.isAudioPlaying === 'function' &&
            audioBridge.isAudioPlaying());
      } catch (_) {
        // An unavailable bridge must not prevent a user-requested update.
        return false;
      }
    }

    function activateUpdate() {
      if (!registration?.waiting || activationRequested) return;
      activationRequested = true;
      registration.waiting.postMessage('ACTIVATE_UPDATE');
    }

    function requestUpdate() {
      if (!registration?.waiting) return;
      if (isAudioPlaying()) {
        showAudioWarning();
      } else {
        activateUpdate();
      }
    }

    function offerUpdate() {
      const worker = registration?.waiting;
      if (!worker || !navigator?.serviceWorker?.controller) return;
      waitingWorker = worker;
      versionKey = scopeKey(worker);
      if (!notice) createNotice();
      if (!reopen) createReopen();
      const dismissed = wasDismissed(versionKey);
      setVisible(notice, !dismissed);
      setVisible(reopen, dismissed);
    }

    function bindRegistration(nextRegistration) {
      registration = nextRegistration;
      registration.addEventListener('updatefound', () => {
        const worker = registration.installing;
        worker?.addEventListener('statechange', () => {
          if (worker.state === 'installed') offerUpdate();
        });
      });
      offerUpdate();
      // Browser HTTP cache must not hide a newer worker on return visits.
      registration.update().catch(() => {});
      return registration;
    }

    function start() {
      if (!navigator?.serviceWorker || typeof navigator.serviceWorker.register !== 'function') {
        return Promise.resolve(null);
      }
      navigator.serviceWorker.addEventListener('controllerchange', () => {
        if (!activationRequested || reloadIssued) return;
        reloadIssued = true;
        reload();
      });
      return navigator.serviceWorker.register('offline-worker.js', {updateViaCache: 'none'})
          .then(bindRegistration)
          .catch((error) => {
            (global.console || console).warn('Offline save unavailable', error);
            return null;
          });
    }

    return Object.freeze({
      start,
      offerUpdate,
      bindRegistration,
      requestUpdate,
      activateUpdate,
      get waitingWorker() { return waitingWorker; },
      get reloadIssued() { return reloadIssued; },
      get activationRequested() { return activationRequested; },
    });
  }

  global.__firdawsWebUpdate = Object.freeze({
    CHANGELOG,
    makeController,
  });

  if (global.navigator && 'serviceWorker' in global.navigator) {
    makeController().start();
  }
})(typeof globalThis === 'object' ? globalThis : window);
