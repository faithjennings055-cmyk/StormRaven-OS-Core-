---
name: Express Static Delivery
description: Preferring express.static over res.sendFile for static assets.
---

When serving files in an Express webserver, prefer the `express.static` middleware over explicit routes using `res.sendFile`.

**Why**:
- **Path Resolution**: `res.sendFile` can be sensitive to `__dirname` resolution in ESM modules, sometimes leading to 404s even when files exist.
- **Performance**: `express.static` is optimized for serving assets, handling ETag, Cache-Control, and range requests natively.
- **Cleanliness**: Removes redundant route handlers for every individual file.

**Implementation**:
`app.use('/static', express.static(path.join(__dirname, 'static')));`
Then link to files via `/static/filename.ext`.

(Observed 2026-11-13)
