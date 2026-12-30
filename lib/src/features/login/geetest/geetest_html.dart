import 'dart:convert';

import '../../../core/constants/bili_constants.dart';
import '../../../data/bili/web_login_repository.dart';

/// 极验 GT3 官方 `gt.0.4.9.js` 页面构建器（API.md 11.6）。
///
/// 安全与协议要点：
/// - 脚本固定为官方 CDN `BiliConstants.geetestScriptUrl`，不加载第三方镜像；
/// - `https: true`（gt.0.4.9.js 源码原生支持）强制极验请求全部走 HTTPS，防止 http 回环页降级；
/// - `gt` / `challenge` 通过 `jsonEncode` 作为 JS 字符串字面量注入，防特殊字符破坏脚本语法；
/// - 成功只回传 `geetest_validate` 与 `geetest_seccode`（不回传任何 Cookie）；
/// - 原生按钮文案不使用「取消」字样（取消链接文案为「暂不验证」），与登录页公共「取消」按钮区分。
String buildAndroidGeetestHtml(GeetestChallenge challenge) {
  return _buildHtml(
    challenge,
    bridgeSendJs: "if (window.BiListenGeetest && typeof window.BiListenGeetest.postMessage === 'function') { window.BiListenGeetest.postMessage(m); }",
    autoVerify: true,
  );
}

String buildLoopbackGeetestHtml(GeetestChallenge challenge, String sid) {
  final encodedSid = jsonEncode(sid);
  return _buildHtml(
    challenge,
    bridgeSendJs:
        "fetch('/cb?sid=' + encodeURIComponent($encodedSid) + '&payload=' + encodeURIComponent(m), {cache: 'no-store'}).catch(function(){});",
    autoVerify: true,
  );
}

String _buildHtml(
  GeetestChallenge challenge, {
  required String bridgeSendJs,
  required bool autoVerify,
}) {
  final gtJs = jsonEncode(challenge.gt);
  final challengeJs = jsonEncode(challenge.challenge);
  final scriptUrl = jsonEncode(BiliConstants.geetestScriptUrl);
  final autoVerifyJs = autoVerify
      ? 'setTimeout(function() { if (!finished && captchaObjRef) { try { captchaObj.verify(); } catch (_) {} } }, 300);'
      : '';

  return '''<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0">
<title>BiListen 安全验证</title>
<style>
  body { margin: 0; background: #F6F8F4; font-family: "PingFang SC", "Microsoft YaHei", sans-serif; color: #171A18; display: flex; align-items: center; justify-content: center; min-height: 100vh; }
  .card { background: #FFFFFF; border: 1px solid #E7ECE6; border-radius: 20px; padding: 28px 24px; max-width: 360px; width: calc(100% - 48px); text-align: center; box-shadow: 0 8px 30px rgba(14,107,79,0.08); }
  h2 { font-size: 18px; margin: 0 0 10px; color: #084C37; }
  p { font-size: 13px; line-height: 1.6; color: #6D756F; margin: 8px 0 18px; }
  #status { font-size: 14px; color: #084C37; margin-bottom: 12px; }
  #gt_mount { display: flex; justify-content: center; width: 100%; margin: 0 auto 12px auto; }
  #btn { background: #0E6B4F; color: #FFFFFF; border: none; border-radius: 999px; padding: 12px 28px; font-size: 15px; font-weight: 600; cursor: pointer; width: 100%; }
  #btn:disabled { background: #D2EDE0; color: #6D756F; cursor: default; }
  #later { display: inline-block; margin-top: 16px; font-size: 13px; color: #6D756F; text-decoration: underline; cursor: pointer; }
  #err { color: #D9484C; font-size: 13px; margin-top: 12px; display: none; }
</style>
</head>
<body>
<div class="card" id="card">
  <h2>B 站账号安全验证</h2>
  <p>完成极验官方图形验证（滑块或点选，以页面实际显示为准）后，将自动返回 BiListen 继续登录。</p>
  <div id="status">正在加载安全验证组件…</div>
  <div id="gt_mount"></div>
  <button id="btn" disabled>加载中…</button>
  <div id="err"></div>
  <a id="later">暂不验证</a>
</div>
<script>
(function() {
  var finished = false;
  var captchaObjRef = null;
  var btn = document.getElementById('btn');
  var statusEl = document.getElementById('status');
  var errEl = document.getElementById('err');

  function rawSend(obj) {
    var m = JSON.stringify(obj);
    $bridgeSendJs
  }

  function showDoneView(title, desc) {
    var card = document.getElementById('card');
    card.innerHTML = '';
    var h = document.createElement('h2');
    h.textContent = title;
    var p = document.createElement('p');
    p.textContent = desc;
    card.appendChild(h);
    card.appendChild(p);
  }

  document.getElementById('later').addEventListener('click', function() {
    if (finished) return;
    finished = true;
    rawSend({type: 'cancel'});
    showDoneView('已退出本次验证', '请回到 BiListen 窗口，可重新发起验证或直接关闭本页。');
  });

  var scriptLoading = false;

  btn.addEventListener('click', function() {
    if (finished) return;
    if (captchaObjRef) {
      try { captchaObjRef.verify(); } catch (_) {}
    } else if (!scriptLoading) {
      loadGtScript();
    }
  });

  // 非阻塞动态加载极验官方脚本：避免 <head> 同步 script 在 CDN 慢响应时阻塞 body 渲染导致白屏、
  // 连「暂不验证」都不可点。12 秒超时提示并允许手动重试；「暂不验证」始终立即可点。
  function loadGtScript() {
    if (finished || scriptLoading) return;
    scriptLoading = true;
    btn.disabled = true;
    btn.textContent = '加载中…';
    statusEl.textContent = '正在加载安全验证组件…';
    errEl.style.display = 'none';

    var settled = false;
    var timeoutTimer = setTimeout(function() {
      if (settled || finished || captchaObjRef) return;
      settled = true;
      scriptLoading = false;
      statusEl.textContent = '安全组件加载超时，可点击下方按钮重试';
      btn.disabled = false;
      btn.textContent = '重新加载安全组件';
      errEl.style.display = 'block';
      errEl.textContent = '访问极验 CDN 超时，请检查网络后点击重试，或直接点「暂不验证」改用扫码登录。';
    }, 12000);

    var s = document.createElement('script');
    s.src = $scriptUrl;
    s.async = true;
    s.onload = function() {
      if (settled) return;
      settled = true;
      clearTimeout(timeoutTimer);
      scriptLoading = false;
      startInit();
    };
    s.onerror = function() {
      if (settled) return;
      settled = true;
      clearTimeout(timeoutTimer);
      scriptLoading = false;
      if (finished) return;
      statusEl.textContent = '安全验证脚本未能加载，可点击重试';
      btn.disabled = false;
      btn.textContent = '重新加载安全组件';
      errEl.style.display = 'block';
      errEl.textContent = '请确认网络可访问极验 CDN（static.geetest.com）后重试，或点「暂不验证」改用扫码登录。';
    };
    document.body.appendChild(s);
  }

  function startInit() {
    if (typeof window.initGeetest !== 'function') {
      btn.textContent = '组件加载失败';
      statusEl.textContent = '安全验证脚本未能加载，请检查网络';
      errEl.style.display = 'block';
      errEl.textContent = '请确认网络可访问极验 CDN（static.geetest.com），或改用扫码登录。';
      return;
    }
    try {
      initGeetest({
        gt: $gtJs,
        challenge: $challengeJs,
        offline: false,
        new_captcha: true,
        https: true,
        product: 'bind',
        width: '300px',
        lang: 'zh-cn'
      }, function(captchaObj) {
        captchaObjRef = captchaObj;
        // B 站 gt 在极验服务端固定下发无感组件（fullpage.js）：必须 appendTo 挂载到容器，
        // 否则 verify() 不创建内部 DOM 而空转（CDP 实测 geetestElCount=0）。挂载后无感通过直走 onSuccess，
        // 风控需要二次验证时自动弹出官方滑块/点选浮层。
        captchaObj.appendTo('#gt_mount');
        captchaObj.onReady(function() {
          if (finished) return;
          statusEl.textContent = '正在发起验证；若未自动弹出窗口，请点击下方按钮';
          btn.disabled = false;
          btn.textContent = '开始安全验证';
          $autoVerifyJs
        });
        captchaObj.onSuccess(function() {
          if (finished) return;
          var v = captchaObj.getValidate() || {};
          if (!v.geetest_validate || !v.geetest_seccode) {
            statusEl.textContent = '未获取到有效验证结果，请点击按钮重试';
            btn.disabled = false;
            btn.textContent = '重新安全验证';
            return;
          }
          finished = true;
          rawSend({type: 'success', validate: v.geetest_validate, seccode: v.geetest_seccode});
          showDoneView('验证已完成', '请回到 BiListen 窗口继续登录操作，本标签页现在可以直接关闭。');
        });
        captchaObj.onError(function(e) {
          if (finished) return;
          statusEl.textContent = '验证组件出现异常，可点击下方按钮重试';
          btn.disabled = false;
          btn.textContent = '重试安全验证';
          errEl.style.display = 'block';
          errEl.textContent = '安全验证组件返回错误，如多次失败建议改用扫码登录。';
        });
        captchaObj.onClose(function() {
          if (finished) return;
          // 用户手动关掉浮层仅恢复按钮可重试（不立即回传 cancel，防止极验内部切换验证类型时误杀会话）。
          statusEl.textContent = '验证窗口已关闭，可点击下方按钮重新验证';
          btn.disabled = false;
          btn.textContent = '重新安全验证';
        });
      });
    } catch (err) {
      statusEl.textContent = '初始化安全验证失败';
      errEl.style.display = 'block';
      errEl.textContent = '请稍后重试或使用扫码登录。';
    }
  }

  // 内联脚本位于 body 底部，DOM 已就绪，立即触发非阻塞脚本加载，不依赖 window.load。
  loadGtScript();
})();
</script>
</body>
</html>''';
}

/// 浏览器标签页收到回环成功/取消响应后的静态提示页（fetch 不会渲染它，主要用于直接访问兜底）。
String buildLoopbackPlainResultHtml(String title, String message) {
  final t = _escapeHtml(title);
  final m = _escapeHtml(message);
  return '''<!DOCTYPE html>
<html lang="zh-CN"><head><meta charset="utf-8"><title>$t</title></head>
<body style="font-family:sans-serif;background:#F6F8F4;text-align:center;padding-top:80px;color:#171A18">
<h2 style="color:#084C37">$t</h2><p>$m</p></body></html>''';
}

String _escapeHtml(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');
