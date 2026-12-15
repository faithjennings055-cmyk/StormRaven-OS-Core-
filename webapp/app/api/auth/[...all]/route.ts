import { getAuth } from "@/lib/auth"
import { toNextJsHandler } from "better-auth/next-js"

export const dynamic = "force-dynamic"

function getHandlers() {
  return toNextJsHandler(getAuth().handler)
}

export async function GET(request: Request) {
  return getHandlers().GET(request)
}

export async function POST(request: Request) {
  return getHandlers().POST(request)
}
