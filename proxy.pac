function FindProxyForURL(url, host) {
  // Auto-generated from services.json — do not edit manually.
  // Regenerate with: bash scripts/generate-pac.sh
  var proxyDomains = [
    // Anthropic (Claude)
    "anthropic.com",
    "claude.ai",

    // OpenAI (ChatGPT)
    "openai.com",
    "chatgpt.com",
    "oaiusercontent.com",

    // Cursor IDE
    "cursor.sh",
    "cursor.com",
    "cursorapi.com",

    // Discord
    "discord.com",
    "discord.gg",
    "discordapp.com",

    // LinkedIn
    "linkedin.com",

    // Sentry
    "sentry.io"
  ];

  for (var i = 0; i < proxyDomains.length; i++) {
    if (dnsDomainIs(host, proxyDomains[i])) {
      return "PROXY " + "PROXY_SERVER_IP" + ":3128";
    }
  }

  return "DIRECT";
}
