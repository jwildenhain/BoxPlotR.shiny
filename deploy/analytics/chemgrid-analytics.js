(function () {
  "use strict";
  var measurementIds = {
    "chemgrid.org": "G-LMCPLNFJPV",
    "www.chemgrid.org": "G-LMCPLNFJPV",
    "molclass.chemgrid.org": "G-0S0YE5CENT",
    "boxplotr.chemgrid.org": "G-J42YT6MQP8",
    "checkerboardr.chemgrid.org": "G-KFX6ZPPV76",
    "growthcurve.chemgrid.org": "G-2WLRQJV9NP",
    "regnetlab.chemgrid.org": "G-WFGJEYXEF6"
  };
  var measurementId = measurementIds[window.location.hostname];
  var trackedHosts = new Set(["chemgrid.org","www.chemgrid.org","molclass.chemgrid.org","boxplotr.chemgrid.org","checkerboardr.chemgrid.org","growthcurve.chemgrid.org","regnetlab.chemgrid.org"]);
  var knownBot = /(?:SleepBot|meta-webindexer|Baiduspider|bingbot|PetalBot|Applebot|UptimeRobot|Sogou web spider|GoogleOther|Googlebot|crawler|spider|bot\b)/i.test(navigator.userAgent || "");
  if (knownBot) return;
  var legacyPath = /^\/cgm(?:\/|$)/.test(window.location.pathname);
  if (legacyPath || !trackedHosts.has(window.location.hostname) || !measurementId || window.__chemgridAnalyticsLoaded) return;
  window.__chemgridAnalyticsLoaded = true;
  window.dataLayer = window.dataLayer || [];
  window.gtag = window.gtag || function () { window.dataLayer.push(arguments); };
  // BoxPlotR's Analytics setup supplies this Google tag ID for loading gtag.js.
  var googleTagId = window.location.hostname === "boxplotr.chemgrid.org" ? "GT-W6J48KPS" : measurementId;
  var googleTag = document.createElement("script");
  googleTag.async = true;
  googleTag.src = "https://www.googletagmanager.com/gtag/js?id=" + encodeURIComponent(googleTagId);
  document.head.appendChild(googleTag);
  window.gtag("js", new Date());
  var centralMeasurementId = measurementIds["chemgrid.org"];
  var eventDestinations = measurementId === centralMeasurementId ? [measurementId] : [measurementId, centralMeasurementId];

  var appNames = {
    "boxplotr.chemgrid.org": "boxplotr",
    "checkerboardr.chemgrid.org": "checkerboardr",
    "growthcurve.chemgrid.org": "growthcurve",
    "regnetlab.chemgrid.org": "regnetlab",
    "molclass.chemgrid.org": "molclass",
    "chemgrid.org": "chemgrid",
    "www.chemgrid.org": "chemgrid"
  };
  var appName = appNames[window.location.hostname] || "unknown";
  var appTitles = {
    chemgrid: "ChemGrid CGM",
    molclass: "MolClass V2",
    boxplotr: "BoxPlotR",
    checkerboardr: "CheckerboardR",
    growthcurve: "GrowthCurve 2.0",
    regnetlab: "RegNetLab"
  };
  var appTitle = appTitles[appName] || document.title || "ChemGrid application";
  if (!document.title) document.title = appTitle;

  // A browser can translate the tab title after the initial page view.
  // Set the Analytics title before configuring either destination so automatic events inherit it too.
  if (appName === "boxplotr") window.gtag("set", "page_title", appTitle);
  window.gtag("set", {app_name:appName,interface:"web"});
  var tagOptions = {app_name:appName,send_page_view:false,cookie_domain:"chemgrid.org",allow_google_signals:false,allow_ad_personalization_signals:false,interface:"web"};
  window.gtag("config", googleTagId, tagOptions);
  if (measurementId !== centralMeasurementId) {
    window.gtag("config", centralMeasurementId, tagOptions);
  }


  function safeName(value) {
    return String(value || "unknown").toLowerCase()
      .replace(/[^a-z0-9_-]+/g, "_").replace(/^_+|_+$/g, "").slice(0, 80) || "unknown";
  }

  function sendAppEvent(eventName, details) {
    var parameters = { app_name: appName, interface: "web", send_to:eventDestinations };
    Object.keys(details || {}).forEach(function (key) { parameters[key] = details[key]; });
    window.gtag("event", eventName, parameters);
  }

  var homepageVersion = "research_20261201";
  var trackingVersion = "home_rendered_20261211";
  function analyticsPath() {
    var path = window.location.pathname;
    if (appName !== "chemgrid") return path;
    // Never classify unknown paths or non-home query routes as the homepage.
    if (path !== "/" && path !== "/index.html") return "/other";
    var params = new URLSearchParams(window.location.search);
    var routeView = params.get("view");
    var allowedViews = ["home","compounds","screens","compare","structure","highlights","genes","atlas","help","contact"];
    if (["atlas","help","contact"].indexOf(routeView) >= 0) return "/" + routeView;
    if (routeView === "structure" && params.has("smiles")) return "/structure";
    if (routeView === "compounds" && params.has("atlas")) return "/compounds";
    if (params.has("compound")) return "/compounds/detail";
    if (params.has("gene")) return "/genes/detail";
    if (routeView === "screen") return "/screens/workspace";
    if (params.has("screen") && params.has("plot")) return "/screens/plot";
    if (params.has("screen")) return "/screens/results";
    if (routeView === "genes") return "/genes";
    var stateView = window.history.state && window.history.state.view;
    if (allowedViews.indexOf(stateView) >= 0 && stateView !== "home") return "/" + stateView;
    // A root request is not evidence that React actually displayed the homepage.
    return document.querySelector('.introPage #start-research') ? "/home" : null;
  }

  var started = false;
  function startApp() {
    if (started) return;
    started = true;
    sendAppEvent("web_app_start", {});
  }
  function complete(kind) {
    sendAppEvent("web_analysis_complete", {analysis_type:kind});
  }
  var shiny = /^(boxplotr|checkerboardr|growthcurve)$/.test(appName);
  var lastPath = "";
  function sendHomepageEvent(name) {
    sendAppEvent(name, {view_name:"home",homepage_version:homepageVersion,tracking_version:trackingVersion,
      page_location:window.location.origin + "/home",page_path:"/home",transport_type:"beacon"});
  }
  function sendPageView() {
    var path = analyticsPath();
    if (!path || path === lastPath) return;
    lastPath = path;
    if (!shiny) startApp();
    var reportPath = appName === "chemgrid" ? path : "/apps/" + appName + path;
    if (appName === "chemgrid") window.gtag("set", {page_location:window.location.origin+path,page_path:reportPath});
    window.gtag("event", "page_view", {app_name:appName,interface:"web",send_to:eventDestinations,page_title:appTitle,page_location:window.location.origin+path,page_path:reportPath});
    sendAppEvent("app_view", {view_name:safeName(path)});
    // Paired with the canonical /home page_view, with identical lifecycle/deduplication.
    if (appName === "chemgrid" && path === "/home") sendHomepageEvent("homepage_view");
  }
  sendPageView();
  if (appName === "chemgrid") {
    // Diagnostic only: shell arrivals can exceed rendered views (aborted/failed app loads).
    sendAppEvent("app_entry", {view_name:safeName(analyticsPath() || "pending"),tracking_version:trackingVersion});
    if (window.MutationObserver && document.body) {
      new window.MutationObserver(sendPageView).observe(document.body, {childList:true,subtree:true});
    }
    document.addEventListener("click", function (event) {
      var target = event.target;
      if (target && !target.closest) target = target.parentElement;
      var control = target && target.closest && target.closest("button, a[href]");
      if (!control || !control.closest('.introPage') || analyticsPath() !== "/home") return;
      var eventName;
      if (control.closest('#start-research') && control.tagName === "BUTTON") {
        // Structural slots survive browser translation; never match displayed text.
        var buttons = document.querySelectorAll('#start-research button');
        var slot = Array.prototype.indexOf.call(buttons, control);
        if (buttons.length === 3) eventName = ["homepage_start_compounds","homepage_start_screens","homepage_start_structure"][slot];
      } else if (control.tagName === "A") {
        try {
          var link = new URL(control.getAttribute("href"), window.location.href);
          if (link.origin === window.location.origin && link.pathname === "/") {
            if (!link.search && link.hash === "#start-research") eventName = "homepage_choose_start";
            if (!link.search && link.hash === "#worked-example") eventName = "homepage_example_guide";
            if (link.searchParams.get("compound") === "SPE01501016" && link.searchParams.get("library") === "Spectrum") eventName = "homepage_example_open";
            if (link.searchParams.get("view") === "help") eventName = "homepage_help_open";
          }
        } catch (ignore) {}
      }
      if (eventName) {
        sendPageView(); // Ensure a click cannot precede its rendered-home denominator.
        sendHomepageEvent(eventName);
      }
    }, true);
  }
  // Count completed searches by category, never by the submitted query or SMILES.
  if (!shiny && window.fetch) {
    // Job identifiers never leave this page. Ignore prior jobs and duplicate polls.
    var pending = new Set();
    function observeResult(path, method, result) {
      var kind;
      if (appName === "chemgrid" && path === "/api/v1/structures/predict") kind = "activity_prediction";
      if (appName === "molclass") {
        if (/^\/api\/v3\/models\/\d+\/molecules\/\d+\/predict$/.test(path)) kind = "model_prediction";
        if (path === "/api/v1/molecules/predict") kind = "submission";
        if (/^\/api\/v1\/jobs\/\d+$/.test(path)) kind = "poll";
      }
      if (appName === "regnetlab") {
        if (/^\/api\/(simulate|infer)$/.test(path)) kind = path.slice(5);
        if (path === "/api/jobs") kind = method === "POST" ? "queue" : "jobs";
      }
      if (!kind || (method !== "POST" && kind !== "poll" && kind !== "jobs")) return;
      result.then(async function (response) {
        if (!response.ok || response.status === 202 && !["queue","submission"].includes(kind)) return;
        var body = await response.clone().json();
        if (!body || body.error || body.ok === false) return;
        if (kind === "submission") {
          if (body.jobId != null) pending.add(String(body.jobId));
        } else if (kind === "poll") {
          var id = path.split("/").pop();
          if (body.status === "FAILED") pending.delete(id);
          if (body.status === "SUCCEEDED" && pending.delete(id)) complete("prediction_job");
        } else if (kind === "queue" || kind === "jobs") {
          (body.jobs || []).forEach(function (job) {
            var id = typeof job === "object" ? job.id : job;
            if (id == null) return;
            if (kind === "queue") pending.add(id);
            if (job.status === "done" && pending.delete(id)) complete("queued_job");
            if (["failed","cancelled"].includes(job.status)) pending.delete(id);
          });
        } else if (kind !== "activity_prediction" || (body.data || body).predictions?.length) complete(kind);
      }).catch(function () {});
    }

    var originalFetch = window.fetch;
    window.fetch = function (resource, options) {
      var requestResult = originalFetch.apply(this, arguments);
      try {
        var requestUrl = new URL(typeof resource === "string" || resource instanceof URL ? resource : resource.url, window.location.href);
        if (requestUrl.origin !== window.location.origin) return requestResult;
        observeResult(requestUrl.pathname, String(options?.method || resource.method || "GET").toUpperCase(), requestResult);
        if (appName !== "chemgrid") return requestResult;
        var searchTypes = {"/api/v1/compounds/search":"compound","/api/v1/structures/search":"structure","/api/v1/genes/search":"gene"};
        var searchType = requestUrl.origin === window.location.origin && searchTypes[requestUrl.pathname];
        if (searchType) {
          var method = searchType === "compound" ? requestUrl.searchParams.get("field") : "unknown";
          if (searchType === "structure" && options && typeof options.body === "string") {
            try { method = JSON.parse(options.body).mode; } catch (ignore) {}
          }
          var allowedMethods = ["name","chemgridId","formula","smiles","cas","inchikey","id","substructure","exact","similarity"];
          var searchMethod = allowedMethods.indexOf(method) >= 0 ? safeName(method) : "other";
          requestResult.then(function (response) {
            if (response.ok) sendAppEvent("search", {search_type:searchType,search_method:searchMethod});
          }).catch(function () {});
        }
      } catch (ignore) {}
      return requestResult;
    };
  }
  ["pushState","replaceState"].forEach(function (method) {
    var original = window.history[method];
    window.history[method] = function () { var result=original.apply(this,arguments); window.setTimeout(sendPageView,0); return result; };
  });
  window.addEventListener("popstate", function () { window.setTimeout(sendPageView,0); });

  if (appName === "molclass") {
    document.addEventListener("click", function (event) {
      var control = event.target.closest && event.target.closest("button, [role=button]");
      if (control) {
        sendAppEvent("app_action", {control_name:safeName(control.id || control.name || control.getAttribute("aria-label")),control_type:"button"});
        return;
      }
      var link = event.target.closest && event.target.closest("a[href]");
      if (link) {
        try {
          var destination = new URL(link.href, window.location.href);
          if (destination.origin === window.location.origin) sendAppEvent("navigation", {view_name:safeName(destination.pathname)});
        } catch (ignore) {}
      }
    }, true);
    document.addEventListener("change", function (event) {
      var target = event.target;
      if (target && target.matches && target.matches("input, select, textarea")) {
        sendAppEvent("input_change", {control_name:safeName(target.id || target.name || target.getAttribute("aria-label")),control_type:safeName(target.type || target.tagName)});
      }
    }, true);
    document.addEventListener("submit", function (event) {
      var form = event.target;
      sendAppEvent("form_submit", {control_name:safeName(form.id || form.name)});
    }, true);
  }

  // Detached blob links never bubble to document. Track only result links.
  if (!shiny) {
    var recordExport = function (link) {
      if (!link || !link.href) return;
      var url = new URL(link.href, window.location.href);
      if (url.origin !== window.location.origin) return;
      if (url.protocol === "blob:" ? !link.download :
          !/^\/api\/(?:download|export|v1\/compounds\/[^/]+\/targets\/export)\//.test(url.pathname)) return;
      sendAppEvent("web_result_download", {transport_type:"beacon"});
    };
    document.addEventListener("click", function (event) {
      recordExport(event.target.closest?.("a[href]"));
    }, true);
    if (window.HTMLAnchorElement) {
      var anchor = window.HTMLAnchorElement.prototype;
      var click = anchor.click;
      anchor.click = function () {
        if (!this.isConnected) { try { recordExport(this); } catch (ignore) {} }
        return click.apply(this, arguments);
      };
    }
  }
  if (shiny) {
    var outputs = {
      boxplotr: ["boxPlot","boxplotStatsTable"],
      checkerboardr: ["ggplotPlot","plotlyPlot","barometerTable","barometerPlot","checkerboardStatsTable"],
      growthcurve: ["GCAparams","GCAheatmaps","platePlot","paramPlatePlot","paramPlateDiffPlot","ScreenParameterTable","ODtime","wellPlot"]
    }[appName];
    var failedOutputs = new Set();
    var requestedUntil = 0;
    function requestResult() { requestedUntil = Date.now() + 120000; }
    document.addEventListener("input", function (event) {
      if (event.target.id === "myData" && event.target.value.trim()) requestResult();
    }, true);

    var shinySessionSent = false;
    var sendSessionStart = function () {
      if (shinySessionSent) return;
      shinySessionSent = true;
      startApp();
      sendAppEvent("app_session_start", {});
      var activeTab = document.querySelector(".nav-tabs li.active a, .tabbable .nav li.active a");
      if (activeTab) {
        var initialTab = activeTab.getAttribute("data-value") || activeTab.getAttribute("href") || activeTab.textContent;
        sendAppEvent("tab_view", {tab_name:safeName(initialTab)});
      }
    };
    if (window.jQuery) window.jQuery(document).one("shiny:connected", sendSessionStart);
    else document.addEventListener("shiny:connected", sendSessionStart);
    document.addEventListener("click", function (event) {
      var download = event.target.closest && event.target.closest("a.shiny-download-link");
      if (download) {
        if (download.classList.contains("disabled") || download.getAttribute("aria-disabled") === "true" || !download.getAttribute("href")) return;
        var downloadFormats = {
          downloadPlotPDF:"pdf",downloadPlotSVG:"svg",downloadPlotEPS:"eps",downloadBoxplotData:"csv",downloadMatrixCSV:"csv",
          wellPlotDownload:"pdf",platePlotDownload:"pdf",paramPlatePlotDownload:"pdf",paramPlateDiffPlotDownload:"pdf",
          downloadWellPlotData:"csv",downloadWellPlotErrorData:"csv",plateDataDownload:"csv",
          PlateParameterTableDownload:"csv",ScreenParameterTableDownload:"csv"
        };
        if (/^(downloadSample\d+|downloadPublished|sampleDataDownload\d*)$/.test(download.id)) {
          sendAppEvent("sample_download", {control_name:safeName(download.id)});
          return;
        }
        // A Shiny download handler can remain enabled while its plot is invalid.
        var related = {
          downloadPlotPDF:["boxPlot","ggplotPlot"], downloadPlotEPS:["boxPlot","ggplotPlot"],
          downloadPlotSVG:["boxPlot","ggplotPlot"], downloadBoxplotData:["boxplotStatsTable"],
          downloadMatrixCSV:["checkerboardStatsTable"], wellPlotDownload:["wellPlot"],
          platePlotDownload:["platePlot"], paramPlatePlotDownload:["paramPlatePlot"],
          paramPlateDiffPlotDownload:["paramPlateDiffPlot"], ScreenParameterTableDownload:["ScreenParameterTable"],
          PlateParameterTableDownload:["GCAparams"], downloadWellPlotData:["wellPlot"],
          downloadWellPlotErrorData:["wellPlot"], plateDataDownload:["platePlot"]
        }[download.id] || [];
        if (related.some(function (id) {
          return failedOutputs.has(id) || document.querySelector("#" + id + ".shiny-output-error");
        })) return;
        var format = downloadFormats[download.id] || "other";
        if (format !== "other") sendAppEvent("web_result_download", {output_format:format,transport_type:"beacon"});
        sendAppEvent("file_download", {control_name:safeName(download.id),file_extension:format,output_format:format});
        return;
      }
      var action = event.target.closest && event.target.closest(".action-button");
      if (action && action.id === "quickStart") requestResult();
      if (action) sendAppEvent("app_action", {control_name:safeName(action.id)});
    }, true);
    document.addEventListener("change", function (event) {
      var target = event.target;
      if (target && target.matches && target.matches('input[type="file"]')) {
        if (!target.files || !target.files.length) return;
        requestResult();
        sendAppEvent("file_upload", {control_name:safeName(target.id),control_type:"file",file_count:target.files ? target.files.length : 0});
        return;
      }
      if (target && target.matches && target.matches("input, select, textarea")) {
        sendAppEvent("input_change", {control_name:safeName(target.id || target.name),control_type:safeName(target.type || target.tagName)});
      }
    }, true);
    if (window.jQuery) {
      window.jQuery(document).on("shown.bs.tab", 'a[data-toggle="tab"]', function (event) {
        var tab = event.target.getAttribute("data-value") || event.target.getAttribute("href") || event.target.textContent;
        sendAppEvent("tab_view", {tab_name:safeName(tab)});
      });
      window.jQuery(document).on("shiny:error", function (event) {
        if (outputs.includes(event.name)) {
          failedOutputs.add(event.name);
          requestedUntil = 0;
        }
      });
      var seenOutputs = new Set();
      window.jQuery(document).on("shiny:value", function (event) {
        if (event.value && !event.value.error) failedOutputs.delete(event.name);
        if (outputs.includes(event.name) && requestedUntil > Date.now() && event.value && !event.value.error) {
          requestedUntil = 0;
          complete("data_result");
        }
        var outputName = safeName(event.name);
        if (outputName === "unknown" || seenOutputs.has(outputName)) return;
        seenOutputs.add(outputName);
        sendAppEvent("output_rendered", {output_name:outputName});
      });
    }
  }
})();
