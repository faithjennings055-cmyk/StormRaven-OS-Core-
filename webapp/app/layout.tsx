import type { Metadata, Viewport } from "next"
import { Analytics } from "@vercel/analytics/next"
import { StoreProvider } from "@/components/store-provider"
import "./globals.css"

export const metadata: Metadata = {
  title: "ÁLFHEIMR — Star Forge Web OS",
  description:
    "A browser-based, hybrid-kernel Web Operating System. Sovereign command terminal meets forensic-grade hardening.",
  generator: "v0.app",
}

export const viewport: Viewport = {
  colorScheme: "dark",
  themeColor: "#07030a",
  userScalable: false,
}

export default function RootLayout({
  children,
}: Readonly<{
  children: React.ReactNode
}>) {
  return (
    <html lang="en" className="dark">
      <body className="font-sans antialiased bg-background text-foreground">
        <StoreProvider>{children}</StoreProvider>
        {process.env.NODE_ENV === "production" && <Analytics />}
      </body>
    </html>
  )
}
