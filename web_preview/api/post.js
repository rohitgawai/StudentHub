const SUPABASE_URL =
  process.env.SUPABASE_URL || 'https://pdcfjkqermynsmezsyyt.supabase.co';
const SUPABASE_ANON_KEY =
  process.env.SUPABASE_ANON_KEY ||
  'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InBkY2Zqa3Flcm15bnNtZXpzeXl0Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODYwMzM3NTksImV4cCI6MjEwMTYwOTc1OX0._az6ftBTGqyFiP_IjdQqyCv_D_6gHHa1X36sTLoyOXI';
const ANDROID_PACKAGE = 'com.example.student_hub';

function escapeHtml(value) {
  return String(value ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

function safeUrl(value) {
  const s = String(value ?? '').trim();
  if (s.startsWith('https://') || s.startsWith('http://')) {
    return s;
  }
  return '';
}

function truncate(text, max = 160) {
  const clean = String(text ?? '').replace(/\s+/g, ' ').trim();
  if (clean.length <= max) return clean;
  return clean.slice(0, max - 1).trimEnd() + '…';
}

function formatDate(iso) {
  if (!iso) return '';
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return '';
  return d.toLocaleString('en-IN', {
    day: 'numeric',
    month: 'short',
    year: 'numeric',
    hour: 'numeric',
    minute: '2-digit',
    hour12: true,
    timeZone: 'Asia/Kolkata',
  });
}

function timeAgo(iso) {
  if (!iso) return '';
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return '';
  const diffSec = Math.max(0, Math.floor((Date.now() - d.getTime()) / 1000));
  if (diffSec < 60) return 'Just now';
  if (diffSec < 3600) return `${Math.floor(diffSec / 60)}m ago`;
  if (diffSec < 86400) return `${Math.floor(diffSec / 3600)}h ago`;
  if (diffSec < 604800) return `${Math.floor(diffSec / 86400)}d ago`;
  return d.toLocaleDateString('en-IN', {
    day: 'numeric',
    month: 'short',
    year: 'numeric',
    timeZone: 'Asia/Kolkata',
  });
}

function formatRole(role) {
  const r = String(role ?? 'student').toLowerCase();
  if (r === 'admin') return 'Admin';
  if (r === 'faculty') return 'Faculty';
  if (r === 'organizer' || r === 'club') return 'Organizer';
  if (r === 'cr') return 'CR';
  return 'Student';
}

function formatBytes(bytes) {
  const n = Number(bytes || 0);
  if (n <= 0) return '';
  return `${(n / (1024 * 1024)).toFixed(1)} MB`;
}

function renderDescription(text) {
  const escaped = escapeHtml(text || '');
  const linked = escaped.replace(
    /(https?:\/\/[^\s<]+)/g,
    (url) => `<a href="${url}" target="_blank" rel="noopener noreferrer">${url}</a>`
  );
  return linked.replace(/\n/g, '<br>');
}

async function supabaseGet(path) {
  const res = await fetch(`${SUPABASE_URL}/rest/v1/${path}`, {
    headers: {
      apikey: SUPABASE_ANON_KEY,
      Authorization: `Bearer ${SUPABASE_ANON_KEY}`,
      Accept: 'application/json',
    },
  });
  if (!res.ok) return null;
  return res.json();
}

function renderShell({ title, description, image, canonicalUrl, bodyHtml, openInAppUrl, apkUrl, versionLabel }) {
  const ogTitle = escapeHtml(title);
  const ogDesc = escapeHtml(truncate(description, 180));
  const ogImage = safeUrl(image);
  const ogUrl = escapeHtml(canonicalUrl);
  const safeApk = safeUrl(apkUrl) || '/';
  const safeOpen = escapeHtml(openInAppUrl);

  return `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0, viewport-fit=cover" />
  <title>${ogTitle}</title>
  <meta name="description" content="${ogDesc}" />

  <!-- Open Graph / WhatsApp / Telegram Preview -->
  <meta property="og:site_name" content="StudentHub" />
  <meta property="og:type" content="article" />
  <meta property="og:title" content="${ogTitle}" />
  <meta property="og:description" content="${ogDesc}" />
  <meta property="og:url" content="${ogUrl}" />
  ${ogImage ? `<meta property="og:image" content="${escapeHtml(ogImage)}" />` : ''}

  <!-- Twitter / X Preview -->
  <meta name="twitter:card" content="${ogImage ? 'summary_large_image' : 'summary'}" />
  <meta name="twitter:title" content="${ogTitle}" />
  <meta name="twitter:description" content="${ogDesc}" />
  ${ogImage ? `<meta name="twitter:image" content="${escapeHtml(ogImage)}" />` : ''}

  <meta name="theme-color" content="#0F172A" />
  <style>
    :root {
      --bg: #f4f6fb;
      --surface: #ffffff;
      --text: #0f172a;
      --muted: #64748b;
      --border: #e2e8f0;
      --primary: #1e88e5;
      --primary-dark: #1565c0;
      --event: #4f46e5;
      --urgent: #e53935;
      --soft: #eff6ff;
      --shadow: 0 10px 30px rgba(15, 23, 42, 0.08);
    }
    @media (prefers-color-scheme: dark) {
      :root {
        --bg: #0b1120;
        --surface: #111827;
        --text: #f1f5f9;
        --muted: #94a3b8;
        --border: #1e293b;
        --soft: #172554;
        --shadow: 0 14px 36px rgba(0, 0, 0, 0.45);
      }
    }
    * { box-sizing: border-box; }
    body {
      margin: 0;
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Inter, sans-serif;
      background: var(--bg);
      color: var(--text);
      line-height: 1.5;
      padding-bottom: 88px;
    }
    a { color: var(--primary); text-decoration: none; word-break: break-word; }
    .topbar {
      position: sticky;
      top: 0;
      z-index: 20;
      background: var(--surface);
      border-bottom: 1px solid var(--border);
      backdrop-filter: blur(12px);
    }
    .topbar-inner {
      max-width: 680px;
      margin: 0 auto;
      padding: 12px 16px;
      display: flex;
      align-items: center;
      justify-content: space-between;
      gap: 12px;
    }
    .brand {
      display: flex;
      align-items: center;
      gap: 10px;
      font-weight: 800;
      font-size: 16px;
      color: var(--text);
    }
    .brand-icon {
      width: 34px;
      height: 34px;
      border-radius: 10px;
      background: linear-gradient(135deg, #1e88e5, #4f46e5);
      color: #fff;
      display: grid;
      place-items: center;
      font-weight: 900;
      font-size: 16px;
      flex-shrink: 0;
    }
    .btn {
      display: inline-flex;
      align-items: center;
      justify-content: center;
      gap: 8px;
      border: 0;
      border-radius: 999px;
      padding: 9px 16px;
      font-size: 13px;
      font-weight: 700;
      cursor: pointer;
      transition: transform 0.12s ease, opacity 0.15s ease;
    }
    .btn:active { transform: scale(0.97); }
    .btn-primary {
      background: linear-gradient(135deg, var(--primary), var(--event));
      color: #fff;
    }
    .btn-outline {
      background: transparent;
      color: var(--text);
      border: 1px solid var(--border);
    }
    .container {
      max-width: 680px;
      margin: 18px auto;
      padding: 0 12px;
    }
    .card {
      background: var(--surface);
      border: 1px solid var(--border);
      border-radius: 20px;
      overflow: hidden;
      box-shadow: var(--shadow);
    }
    .card-pad { padding: 16px 16px 18px; }
    .author-row {
      display: flex;
      align-items: center;
      gap: 11px;
      margin-bottom: 14px;
    }
    .avatar {
      width: 42px;
      height: 42px;
      border-radius: 50%;
      object-fit: cover;
      background: linear-gradient(135deg, #1e88e5, #6366f1);
      color: #fff;
      display: grid;
      place-items: center;
      font-weight: 800;
      font-size: 16px;
      flex-shrink: 0;
    }
    .author-meta { min-width: 0; flex: 1; }
    .author-name {
      font-weight: 700;
      font-size: 14.5px;
      line-height: 1.3;
      display: flex;
      align-items: center;
      gap: 6px;
      flex-wrap: wrap;
    }
    .author-name .name-text {
      overflow-wrap: anywhere;
    }
    .submeta {
      margin-top: 2px;
      font-size: 12px;
      color: var(--muted);
      line-height: 1.35;
    }
    .nowrap { white-space: nowrap; }
    .badges {
      display: flex;
      flex-wrap: wrap;
      gap: 6px;
      margin-bottom: 10px;
    }
    .chip {
      display: inline-flex;
      align-items: center;
      gap: 4px;
      padding: 4px 10px;
      border-radius: 999px;
      font-size: 11px;
      font-weight: 700;
      background: var(--soft);
      color: var(--primary);
      letter-spacing: 0.02em;
    }
    .chip-event { background: rgba(79, 70, 229, 0.12); color: #6366f1; }
    .chip-urgent { background: rgba(229, 57, 53, 0.12); color: #ef4444; }
    .chip-role { background: rgba(100, 116, 139, 0.14); color: var(--muted); font-size: 10.5px; padding: 2px 8px; flex-shrink: 0; white-space: nowrap; }
    .title {
      margin: 0 0 8px;
      font-size: 20px;
      line-height: 1.3;
      letter-spacing: -0.02em;
    }
    .description {
      margin: 0 0 14px;
      font-size: 14.5px;
      color: var(--text);
      opacity: 0.92;
      white-space: normal;
    }
    .event-box {
      background: rgba(79, 70, 229, 0.08);
      border: 1px solid rgba(79, 70, 229, 0.22);
      border-radius: 14px;
      padding: 12px 14px;
      margin-bottom: 14px;
      display: grid;
      gap: 6px;
      font-size: 13.5px;
    }
    .gallery-wrap {
      margin: 0 0 14px;
      border-radius: 14px;
      overflow: hidden;
      border: 1px solid var(--border);
      background: var(--bg);
    }
    .gallery {
      display: flex;
      overflow-x: auto;
      scroll-snap-type: x mandatory;
      gap: 0;
      background: var(--bg);
    }
    .gallery img {
      width: 100%;
      height: auto;
      max-height: 75vh;
      object-fit: contain;
      flex: 0 0 100%;
      scroll-snap-align: center;
      display: block;
    }
    .gallery-hint {
      font-size: 11.5px;
      color: var(--muted);
      text-align: center;
      padding: 7px 12px;
      border-top: 1px solid var(--border);
      background: var(--surface);
    }
    .attachment-note {
      display: flex;
      align-items: center;
      justify-content: space-between;
      gap: 10px;
      background: var(--bg);
      border: 1px dashed var(--border);
      border-radius: 12px;
      padding: 11px 14px;
      font-size: 13px;
      margin-bottom: 14px;
    }
    .actions {
      display: grid;
      grid-template-columns: repeat(2, 1fr);
      gap: 10px;
      padding-top: 12px;
      border-top: 1px solid var(--border);
    }
    .actions.actions-3 {
      grid-template-columns: repeat(3, 1fr);
    }
    .action-btn {
      display: flex;
      align-items: center;
      justify-content: center;
      gap: 6px;
      padding: 10px 10px;
      border-radius: 12px;
      border: 1px solid var(--border);
      background: transparent;
      color: var(--text);
      font-weight: 600;
      font-size: 13.5px;
      white-space: nowrap;
      cursor: pointer;
    }
    .action-btn:hover { background: var(--bg); }
    .bottom-bar {
      position: fixed;
      left: 0;
      right: 0;
      bottom: 0;
      z-index: 30;
      background: var(--surface);
      border-top: 1px solid var(--border);
      padding: 10px 16px calc(10px + env(safe-area-inset-bottom));
      box-shadow: 0 -8px 24px rgba(15, 23, 42, 0.08);
    }
    .bottom-inner {
      max-width: 680px;
      margin: 0 auto;
      display: flex;
      align-items: center;
      justify-content: space-between;
      gap: 12px;
    }
    .bottom-copy { min-width: 0; }
    .bottom-copy strong { display: block; font-size: 13.5px; }
    .bottom-copy span { display: block; font-size: 12px; color: var(--muted); }
    .modal-backdrop {
      position: fixed;
      inset: 0;
      z-index: 50;
      background: rgba(2, 6, 23, 0.62);
      display: none;
      align-items: flex-end;
      justify-content: center;
      padding: 16px;
    }
    .modal-backdrop.open { display: flex; }
    .modal {
      width: 100%;
      max-width: 330px;
      background: var(--surface);
      border-radius: 20px;
      padding: 20px 18px 16px;
      border: 1px solid var(--border);
      box-shadow: var(--shadow);
      text-align: center;
    }
    .modal h3 { margin: 10px 0 4px; font-size: 17px; letter-spacing: -0.01em; }
    .modal p { margin: 0 0 16px; font-size: 13.5px; color: var(--muted); }
    .modal-actions { display: flex; gap: 8px; justify-content: center; }
    .modal-actions .btn { flex: 1; padding: 11px 14px; font-size: 13.5px; white-space: nowrap; }
    .modal-dismiss {
      margin-top: 8px;
      padding: 6px 12px;
      font-size: 12.5px;
      font-weight: 600;
      color: var(--muted);
      background: transparent;
      border: 0;
      cursor: pointer;
    }
    .empty { text-align: center; padding: 48px 24px; }
    .empty h2 { margin: 10px 0 8px; }
    .empty p { color: var(--muted); margin: 0 0 20px; }
    @media (min-width: 640px) {
      .modal-backdrop { align-items: center; }
      .gallery img { max-height: 520px; }
    }
  </style>
</head>
<body>
  <header class="topbar">
    <div class="topbar-inner">
      <a href="/" class="brand">
        <span class="brand-icon">S</span>
        <span>StudentHub</span>
      </a>
      <button type="button" class="btn btn-primary" onclick="promptApp('header')">Open App</button>
    </div>
  </header>

  <main class="container">
    ${bodyHtml}
  </main>

  <div class="bottom-bar">
    <div class="bottom-inner">
      <div class="bottom-copy">
        <strong>Explore more on StudentHub</strong>
        <span>${versionLabel ? `Latest Android app ${escapeHtml(versionLabel)}` : 'Get updates, events & campus posts'}</span>
      </div>
      <a href="${escapeHtml(safeApk)}" class="btn btn-primary">Download App</a>
    </div>
  </div>

  <div class="modal-backdrop" id="appPrompt" onclick="if(event.target===this)closePrompt()">
    <div class="modal">
      <div class="brand-icon" style="width:42px;height:42px;font-size:19px;margin:0 auto;border-radius:12px;">S</div>
      <h3 id="promptTitle">Download StudentHub</h3>
      <p id="promptBody">App not installed on this device.</p>
      <div class="modal-actions">
        <a href="${escapeHtml(safeApk)}" class="btn btn-primary">Download</a>
      </div>
      <button type="button" class="modal-dismiss" onclick="closePrompt()">Cancel</button>
    </div>
  </div>

  <script>
    const APP_INTENT_URL = ${JSON.stringify(openInAppUrl)};
    const IS_ANDROID = /Android/i.test(navigator.userAgent);

    function showPrompt(action) {
      const title = document.getElementById('promptTitle');
      const body = document.getElementById('promptBody');
      if (action === 'register') {
        title.textContent = 'Download StudentHub';
        body.textContent = 'Download the app to register for this event.';
      } else if (action === 'attachment') {
        title.textContent = 'Download StudentHub';
        body.textContent = 'Download the app to view attached files.';
      } else if (action === 'like' || action === 'save') {
        title.textContent = 'Download StudentHub';
        body.textContent = 'Download the app to ' + action + ' this post.';
      } else {
        title.textContent = 'Download StudentHub';
        body.textContent = 'App not installed on this device.';
      }
      document.getElementById('appPrompt').classList.add('open');
    }

    function promptApp(action) {
      if (IS_ANDROID && APP_INTENT_URL) {
        let fallbackUrl = '';
        try {
          const u = new URL(window.location.href);
          u.searchParams.set('install', '1');
          u.searchParams.set('action', action || 'header');
          fallbackUrl = u.toString();
        } catch (_) {}
        const intentWithFallback = fallbackUrl
          ? APP_INTENT_URL.replace(/;end$/, ';S.browser_fallback_url=' + encodeURIComponent(fallbackUrl) + ';end')
          : APP_INTENT_URL;
        window.location.href = intentWithFallback;
        return;
      }
      showPrompt(action);
    }

    function closePrompt() {
      document.getElementById('appPrompt').classList.remove('open');
      try {
        const u = new URL(window.location.href);
        if (u.searchParams.has('install')) {
          u.searchParams.delete('install');
          u.searchParams.delete('action');
          window.history.replaceState({}, '', u.pathname + u.search + u.hash);
        }
      } catch (_) {}
    }

    (function () {
      try {
        const params = new URLSearchParams(window.location.search);
        if (params.get('install') === '1') {
          showPrompt(params.get('action') || 'header');
        }
      } catch (_) {}
    })();
  </script>
</body>
</html>`;
}

export default async function handler(req, res) {
  res.setHeader('Content-Type', 'text/html; charset=utf-8');
  res.setHeader('Cache-Control', 'public, s-maxage=60, stale-while-revalidate=300');

  const rawId = Array.isArray(req.query.id) ? req.query.id[0] : req.query.id;
  const postId = String(rawId ?? '').trim();
  const host = req.headers['x-forwarded-host'] || req.headers.host || 'studenthub-campus.vercel.app';
  const protocol = req.headers['x-forwarded-proto'] || 'https';
  const baseUrl = `${protocol}://${host}`;

  if (!postId) {
    res.statusCode = 404;
    return res.end(
      renderShell({
        title: 'StudentHub',
        description: 'Campus updates, events, and announcements.',
        canonicalUrl: baseUrl,
        openInAppUrl: 'studenthub://open',
        apkUrl: '/',
        versionLabel: '',
        bodyHtml: `<div class="card empty"><h2>Link not found</h2><p>This StudentHub link appears to be invalid.</p><a href="/" class="btn btn-primary">Go to StudentHub</a></div>`,
      })
    );
  }

  let post = null;
  let latestUpdate = null;

  try {
    const encodedId = encodeURIComponent(postId);
    const [postsData, updatesData] = await Promise.all([
      supabaseGet(
        `posts?id=eq.${encodedId}&select=id,title,description,category,department,author_name,author_role,author_avatar_url,image_url,image_urls,is_urgent,is_pinned,like_count,venue,event_date,registration_deadline,attachments,created_at&limit=1`
      ),
      supabaseGet(
        'app_updates?select=apk_url,version_name,file_size_bytes&order=version_code.desc&limit=1'
      ),
    ]);
    if (Array.isArray(postsData) && postsData.length > 0) post = postsData[0];
    if (Array.isArray(updatesData) && updatesData.length > 0) latestUpdate = updatesData[0];
  } catch (_) {
    // Fall through to graceful error state
  }

  const apkUrl = latestUpdate?.apk_url || '/';
  const versionParts = [
    latestUpdate?.version_name ? `v${latestUpdate.version_name}` : '',
    formatBytes(latestUpdate?.file_size_bytes),
  ].filter(Boolean);
  const versionLabel = versionParts.join(' · ');

  if (!post) {
    res.statusCode = 404;
    return res.end(
      renderShell({
        title: 'Post not found · StudentHub',
        description: 'This post or event may have been deleted or moved.',
        canonicalUrl: `${baseUrl}/post/${encodeURIComponent(postId)}`,
        openInAppUrl: `intent://post/${encodeURIComponent(postId)}#Intent;scheme=studenthub;package=${ANDROID_PACKAGE};end`,
        apkUrl,
        versionLabel,
        bodyHtml: `<div class="card empty">
          <h2>Post not available</h2>
          <p>This StudentHub post or event may have been removed, or the link may be expired.</p>
          <a href="${escapeHtml(safeUrl(apkUrl) || '/')}" class="btn btn-primary">Download StudentHub App</a>
        </div>`,
      })
    );
  }

  const cat = String(post.category || '').toLowerCase();
  const isEvent = ['event', 'workshop'].includes(cat);
  const isGallery = cat === 'gallery';
  const segment = isEvent ? 'event' : isGallery ? 'gallery' : 'post';
  const canonicalUrl = `${baseUrl}/${segment}/${encodeURIComponent(post.id)}`;
  const openInAppUrl = `intent://${segment}/${encodeURIComponent(post.id)}#Intent;scheme=studenthub;package=${ANDROID_PACKAGE};end`;

  const images = [];
  if (Array.isArray(post.image_urls)) {
    for (const u of post.image_urls) {
      const cleaned = safeUrl(u);
      if (cleaned && !images.includes(cleaned)) images.push(cleaned);
    }
  }
  const singleImg = safeUrl(post.image_url);
  if (singleImg && !images.includes(singleImg)) images.unshift(singleImg);

  const attachments = Array.isArray(post.attachments) ? post.attachments : [];
  const avatarUrl = safeUrl(post.author_avatar_url);
  const authorName = post.author_name || 'StudentHub';
  const authorInitial = authorName.trim().charAt(0).toUpperCase() || 'S';

  const metaDescription = isEvent && post.event_date
    ? `${formatDate(post.event_date)}${post.venue ? ` · ${post.venue}` : ''} — ${post.description || ''}`
    : post.description || `Shared on StudentHub${post.department ? ` · ${post.department}` : ''}`;

  const galleryHtml =
    images.length > 0
      ? `<div class="gallery-wrap"><div class="gallery">${images
          .map((img) => `<img src="${escapeHtml(img)}" alt="${escapeHtml(post.title || 'StudentHub post image')}" loading="eager" />`)
          .join('')}</div>${
          images.length > 1
            ? `<div class="gallery-hint">Swipe to view all ${images.length} photos</div>`
            : ''
        }</div>`
      : '';

  const eventBoxHtml = isEvent
    ? `<div class="event-box">
        ${post.event_date ? `<div><strong>📅 When:</strong> ${escapeHtml(formatDate(post.event_date))}</div>` : ''}
        ${post.venue ? `<div><strong>📍 Venue:</strong> ${escapeHtml(post.venue)}</div>` : ''}
        ${post.registration_deadline ? `<div><strong>⏳ Register by:</strong> ${escapeHtml(formatDate(post.registration_deadline))}</div>` : ''}
      </div>`
    : '';

  const attachmentHtml =
    attachments.length > 0
      ? `<div class="attachment-note">
          <span>📄 ${attachments.length} attachment${attachments.length > 1 ? 's' : ''} included</span>
          <button class="btn btn-outline" style="padding:6px 12px;font-size:12px;" onclick="promptApp('attachment')">Open in App</button>
        </div>`
      : '';

  const timeText = timeAgo(post.created_at);
  const submetaHtml = [
    post.department ? escapeHtml(post.department) : '',
    timeText ? `<span class="nowrap">${escapeHtml(timeText).replace(/ /g, '&nbsp;')}</span>` : '',
  ]
    .filter(Boolean)
    .join(' · ');

  const bodyHtml = `<article class="card">
    <div class="card-pad">
      <div class="author-row">
        ${
          avatarUrl
            ? `<img class="avatar" src="${escapeHtml(avatarUrl)}" alt="${escapeHtml(authorName)}" />`
            : `<div class="avatar">${escapeHtml(authorInitial)}</div>`
        }
        <div class="author-meta">
          <div class="author-name">
            <span class="name-text">${escapeHtml(authorName)}</span>
            <span class="chip chip-role">${escapeHtml(formatRole(post.author_role))}</span>
          </div>
          <div class="submeta">${submetaHtml}</div>
        </div>
      </div>

      <h1 class="title">${escapeHtml(post.title || 'StudentHub Update')}</h1>
      ${eventBoxHtml}
      ${post.description ? `<div class="description">${renderDescription(post.description)}</div>` : ''}
      ${galleryHtml}
      ${attachmentHtml}

      <div class="actions${isEvent ? ' actions-3' : ''}">
        <button class="action-btn" onclick="promptApp('like')">❤️ ${Number(post.like_count || 0)}</button>
        <button class="action-btn" onclick="promptApp('save')">🔖 Save</button>
        ${isEvent ? `<button class="action-btn" onclick="promptApp('register')">🎟 Register</button>` : ''}
      </div>
    </div>
  </article>`;

  res.statusCode = 200;
  return res.end(
    renderShell({
      title: `${post.title || 'Shared Post'} · StudentHub`,
      description: metaDescription,
      image: images[0] || '',
      canonicalUrl,
      openInAppUrl,
      apkUrl,
      versionLabel,
      bodyHtml,
    })
  );
}
