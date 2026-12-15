const DEVELOPMENT_SECRET = "local-only-not-for-production-auth-secret"

export function getAuthSecret(): string {
  const secret = process.env.BETTER_AUTH_SECRET
  if (secret) return secret

  if (process.env.NODE_ENV === "development") {
    return DEVELOPMENT_SECRET
  }

  throw new Error("BETTER_AUTH_SECRET must be set outside development.")
}
