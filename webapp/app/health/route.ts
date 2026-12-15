import { buildStatusPayload, jsonOk, optionsOk } from "@/lib/bifrost-server"

function statusResponse() {
  const status = buildStatusPayload()
  return jsonOk({ ...status, data: status })
}

export async function GET() {
  return statusResponse()
}

export async function POST() {
  return statusResponse()
}

export async function OPTIONS() { return optionsOk() }
