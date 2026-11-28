import { NextResponse } from "next/server"

// Builds live on the GitHub release now, so this route resolves a requested
// name to the asset that actually exists. Unknown names 404 on purpose: a
// redirect to a file that isn't there looks like a working link and isn't.
const RELEASE_BASE =
  "https://github.com/faithjennings055-cmyk/StormRaven-OS-Core-/releases/download/v3.9.0-artifacts"

const ASSETS: Record<string, string> = {
  "StormRavenOS-Infinity-Protocol-v3.9.0-amd64.iso": "StormRavenOS-Ubuntu-26.04-amd64.iso",
  "StormRavenOS-Ubuntu-26.04-amd64.iso": "StormRavenOS-Ubuntu-26.04-amd64.iso",
  "StormRavenOS-Tiny-32bit-UEFI.iso": "StormRavenOS-Tiny-32bit-UEFI.iso",
  "StormRavenOS-Win11-Ymir-Edition.iso": "StormRavenOS-Win11-Ymir-Edition.iso.part00",
  "StormRavenOS.apk": "StormRavenOS.apk",
  "StormRavenOS.ipa": "StormRavenOS.ipa",
}

export async function GET(_req: Request, ctx: { params: Promise<{ slug: string[] }> }) {
  const { slug } = await ctx.params
  const requested = slug?.join("/") || "StormRavenOS-Ubuntu-26.04-amd64.iso"
  const asset = ASSETS[requested]
  if (!asset) {
    return NextResponse.json({ error: `no published build named ${requested}` }, { status: 404 })
  }
  return NextResponse.redirect(`${RELEASE_BASE}/${asset}`, 307)
}
