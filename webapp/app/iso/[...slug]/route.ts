import { NextResponse } from "next/server"

// Builds live on the GitHub release now. Split builds go to the release page
// so users can fetch every part instead of receiving an incomplete ISO.
// Tiny is intentionally absent: shipped ISO kernel-panicked in VM tests (2026-12-16).
// Windows Ymir ISO parts exist but boot/install are unverified.
const RELEASE_BASE =
  "https://github.com/faithjennings055-cmyk/StormRaven-OS-Core-/releases/download/v3.9.0-artifacts"
const RELEASE_PAGE =
  "https://github.com/faithjennings055-cmyk/StormRaven-OS-Core-/releases/tag/v3.9.0-artifacts"

const ASSETS: Record<string, string> = {
  "StormRavenOS-Infinity-Protocol-v3.9.0-amd64.iso": RELEASE_PAGE,
  "StormRavenOS-Ubuntu-26.04-amd64.iso": RELEASE_PAGE,
  "StormRavenOS-Win11-Ymir-Edition.iso": RELEASE_PAGE,
  "StormRavenOS-Infinity-Micro-GUI-v3.9.0-amd64.iso": `${RELEASE_BASE}/StormRavenOS-Infinity-Micro-GUI-v3.9.0-amd64.iso`,
  "StormRavenOS-Win11-Full-v3.9.0-x64.zip": `${RELEASE_BASE}/StormRavenOS-Win11-Full-v3.9.0-x64.zip`,
  "stormraven-os_3.9.0_amd64.deb": `${RELEASE_BASE}/stormraven-os_3.9.0_amd64.deb`,
  "StormRavenOS.apk": `${RELEASE_BASE}/StormRavenOS.apk`,
  "StormRavenOS.ipa": `${RELEASE_BASE}/StormRavenOS.ipa`,
}

export async function GET(_req: Request, ctx: { params: Promise<{ slug: string[] }> }) {
  const { slug } = await ctx.params
  const requested = slug?.join("/") || "StormRavenOS-Ubuntu-26.04-amd64.iso"
  const assetUrl = ASSETS[requested]
  if (!assetUrl) {
    return NextResponse.json({ error: `no published build named ${requested}` }, { status: 404 })
  }
  return NextResponse.redirect(assetUrl, 307)
}
