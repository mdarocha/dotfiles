{ config, pkgs, ... }:
{
  # appearance
  theme = {
    # omp 19.3 restyled the built-in solarized themes; ./themes keeps the canonical palette.
    dark = "dark-solarized-classic";
    light = "light-solarized-classic";
  };
  symbolPreset = "nerd";
  terminal.showProgress = true;
  tui.textSizing = true;
  tui.vimMode = true;
  tui.vimYankToClipboard = true;
  tui.codeFrame = true;
  display.cacheMissMarker = true;

  # model
  defaultThinkingLevel = "auto";
  hideThinkingBlock = true;
  thinkingTitles = true;
  modelRoles = {
    tiny = "local/lfm2.5-230m:off";
    memory = "anthropic/claude-haiku-5-5";
    web = "web/hosted";
  };
  retry = {
    fallbackChains = {
      memory = [
        "openai-codex/gpt-6-luna"
        "github-copilot/claude-haiku-5.5"
      ];
      # The wildcard keeps the id and lands on Copilot's 328K rows; the -1m rows are the same model and price.
      "anthropic/claude-sonnet-5-6" = [
        "github-copilot/claude-sonnet-5.6-1m"
        "github-copilot/claude-sonnet-5.5-1m"
      ];
      "anthropic/claude-opus-5-6" = [
        "github-copilot/claude-opus-5.6-1m"
        "github-copilot/claude-opus-5.5-1m"
      ];
      "anthropic/*" = [ "github-copilot/*" ];
      web = [
        "web/exa"
        "web/public"
      ];
      judge = [
        "github-copilot/gpt-6-luna-decisions"
        "github-copilot/microsoft-decision-1-1"
      ];
    };
    usageAwareFallback = true;
    usageReservePct = 5;
    usageReservePolicy = "auto";
    fallbackOn = "usage-limit";
  };

  # interaction
  steeringMode = "all";
  followUpMode = "all";
  gc = {
    strip = true;
    stripAfterDays = 90;
  };
  doubleEscapeAction = "tree";
  title.refreshAfterPrompts = 3;
  todo.midRunNudges = "backoff";
  input.confirmInterrupt = true;
  startup.checkUpdate = false;
  setupVersion = 3;
  marketplace.autoUpdate = "off";
  features.unexpectedStopDetection = "smart";
  error.notify = "on";

  # context
  contextPromotion.enabled = true;
  compaction = {
    methodOrder = [
      "remote"
      "handoff"
      "snapcompact"
      "soft"
    ];
  };
  extendedContext = true;

  # memory
  memory.backend = "mnemopi";
  autolearn.enabled = true;
  mnemopi = {
    scoping = "per-project-tagged";
    polyphonicRecall = true;
    enhancedRecall = true;
    proactiveLinking = true;
    recallRelevance = "auto";
    # Polish content in several projects; "en" embeddings recall it poorly.
    embeddingVariant = "multilingual";
    # e5 scores unrelated stored memories 0.71-0.85 against each other, so the 0.65 default floor filters nothing.
    denseMinCosine = 0.8;
    injectionTokenLimit = 2500;
  };

  security.enabled = true;
  github.enabled = true;
  gitlab.enabled = true;
  edit.autoRepair.enabled = true;
  lsp.diagnosticsOnEdit = true;
  secrets.enabled = true;
  # Auto mode's classifier fallback chain needs more than the 30s default.
  extensionHandlers.toolCallTimeoutMs = 90000;
  # Lets auto mode show "checking" and "blocked" on the tool calls themselves.
  extensionRenderers.transcriptPresenters = true;
  ttsr = {
    repeatMode = config.mdarocha.llm-agents.ruleRepeat.mode;
    repeatGap = config.mdarocha.llm-agents.ruleRepeat.gap;
  };

  # tasks
  task = {
    isolation = {
      enabled = true;
      commits = "ai";
    };
    eager = "preferred";
    enableEffort = true;
    maxEffort = "high";
    capEffortAtParent = false;
    maxRecursionDepth = 2;
    perCallModel = "on";
  };

  # providers
  providers = {
    fetch = "local";
    webSearchProviderChoice = true;
    anthropic.slowMode = "auto";
    tinyModelDevice = "auto";
    tinyModelDtype = "auto";
  };
  speech.enhanced = true;
  telemetry.otlpExportEnabled = false;

  # Stencil services (Spotlight, the ABKit WebKit engine from build.stencil.so) stay off.
  spotlight.experiment.enabled = false;
  models.noSpotlight = true;
  browser.webkit = false;

  # binary analysis: Nix-provided Ghidra and the shared agent Python env (has pyghidra)
  ghidra = {
    installDir = config.mdarocha.llm-agents.environment.env.GHIDRA_INSTALL_DIR;
    python = "${config.mdarocha.llm-agents.environment.env.VIRTUAL_ENV}/bin/python";
  };

  # composer
  composer.shape = "claude";

  worktree.onExit = "remove";

  # sharing and omp.sh services
  share.store = "gist";
  # The stream server can't be self-hosted; loopback keeps `omp stream` off omp.sh.
  stream.serverUrl = "http://localhost";
  dev.autoqa = false;

  # omp config audit decisions (see the omp-config skill)
  # These comments are durable audit state; future runs must preserve them.
  # - modelRoles.{default,smol,slow,plan,task,commit,advisor,vision}: intentionally left unmanaged; skip in future audits.
  # - power.sleepPrevention: intentionally left unmanaged; skip in future audits.
  # - textVerbosity: intentionally left unmanaged; skip in future audits.
  # - stt.enabled: intentionally left unmanaged; skip in future audits.
  # - stt.submitTrigger: intentionally left unmanaged; skip in future audits.
  # - modelRoles.dictation: intentionally left unmanaged; skip in future audits.
  # - modelRoles.speech: intentionally left unmanaged; skip in future audits.
  # - modelRoles.judge: intentionally left unmanaged; skip in future audits.
  # - retry.fallbackChains.dictation: intentionally left unmanaged; skip in future audits.
  # - eval.tools.enabled: declined as a new setting; skip in future audits.
  # - auth.encrypt: declined as a new setting; skip in future audits.
  # - input.confirmClear: declined as a new setting; skip in future audits.
  # - input.confirmExit: declined as a new setting; skip in future audits.
  # - task.pendingJobs: declined as a new setting; skip in future audits.
  # - task.peerMessaging: declined as a new setting; skip in future audits.
  # - usage.refreshInterval: declined as a new setting; skip in future audits.
  # - lsp.projectConfig: declined as a new setting; skip in future audits.
  # - lsp.localBinaries: declined as a new setting; skip in future audits.
  # - lsp.workspaceDiagnostics: declined as a new setting; skip in future audits.
  # - display.usage.items: declined as a new setting; skip in future audits.
  # - steeringTarget: declined as a new setting; skip in future audits.
  # - tools.textToolCalls: declined as a new setting; skip in future audits.
  # - features.yieldToAsk: declined as a new setting; skip in future audits.
  # - retry.fallbackChains.vision: intentionally left unmanaged; skip in future audits.
  # - auth.broker: intentionally left unmanaged; skip in future audits.
  # - modelRoles.image: intentionally left unmanaged; skip in future audits.
  # - retry.fallbackChains.image: intentionally left unmanaged; skip in future audits.

}
