import express from 'express';
import path from 'path';
import { fileURLToPath } from 'url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

const app = express();
const port = 3001;

app.use('/static', express.static(path.join(__dirname, 'static')));

app.use((req, res, next) => {
  if (req.path.endsWith('.mobileconfig') || req.path.endsWith('.sh') || req.path.endsWith('.sha256') || req.path.endsWith('.pdf')) {
    return res.redirect(301, `/static${req.url}`);
  }
  next();
});

import fs from 'fs';

app.get('/file/:iso', (req, res) => {
  const isoMap = {
    'ubuntu': 'StormRavenOS-Ubuntu-26.04-amd64.iso',
    'win11': 'StormRavenOS-Windows11-25H2-x64.iso',
    'tiny': 'StormRavenOS-Tiny-32bit-UEFI.iso',
  };
  const filename = isoMap[req.params.iso];
  if (!filename) return res.status(404).send('ISO not found');

  const filePath = path.join('/tmp/iso', filename);
  if (!fs.existsSync(filePath)) return res.status(404).send('ISO file not found on server');

  const stat = fs.statSync(filePath);
  const fileSize = stat.size;
  const range = req.headers.range;

  if (range) {
    const parts = range.replace(/bytes=/, "").split("-");
    const start = parseInt(parts[0], 10);
    const end = parts[1] ? parseInt(parts[1], 10) : fileSize - 1;
    const chunksize = (end - start) + 1;
    const fileStream = fs.createReadStream(filePath, { start, end });
    res.writeHead(206, {
      'Content-Range': `bytes ${start}-${end}/${fileSize}`,
      'Accept-Ranges': 'bytes',
      'Content-Length': chunksize,
      'Content-Type': 'application/x-iso9660-image',
    });
    fileStream.pipe(res);
  } else {
    res.writeHead(200, {
      'Content-Length': fileSize,
      'Content-Type': 'application/x-iso9660-image',
      'Accept-Ranges': 'bytes',
    });
    fs.createReadStream(filePath).pipe(res);
  }
});

app.get('/mdm', (req, res) => {
  res.send(`
    <!DOCTYPE html>
    <html lang="en">
    <head>
      <meta charset="UTF-8">
      <title>StormRaven MDM Hub</title>
      <style>
        body { background: #0a0a0a; color: #e0e0e0; font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, Helvetica, Arial, sans-serif; padding: 40px; text-align: center; }
        .hub-card { background: #1a1a1a; border: 1px solid #333; border-radius: 12px; padding: 20px; max-width: 600px; margin: 20px auto; text-align: left; box-shadow: 0 4px 12px rgba(0,0,0,0.5); }
        a { color: #00ffcc; text-decoration: none; font-weight: bold; }
        h1 { color: #fff; margin-bottom: 10px; }
        .status { font-size: 0.8em; color: #888; margin-top: 30px; }
        .category { color: #aaa; font-size: 0.9em; text-transform: uppercase; letter-spacing: 1px; margin-bottom: 10px; display: block; }
      </style>
    </head>
    <body>
      <h1 style="color: white;">Sovereign MDM Hub</h1>
      <p>Fleet management for StormRaven OS Devices</p>
<p><a href="/download" style="color: #fff; background: #00ffcc; color: #000; padding: 5px 10px; border-radius: 5px; font-size: 0.8em;">🌐 Access Range-Capable ISO Downloads</a></p>
      <div class="hub-card">
        <span class="category">📦 Fleet Profiles</span>
        <p>Master All-in-One: <a href="/static/all.mobileconfig">Install All</a></p>
        <p>ÁLFHEIMR Web OS: <a href="/static/Alfheimr-StarForge-WebOS.mobileconfig">Install ÁLFHEIMR</a></p>
      </div>
      <div class="hub-card">
        <span class="category">🛠️ Enrollment</span>
        <p>Full MDM Enrollment: <a href="/static/StormRaven-Full-MDM-Enroll.mobileconfig">Enroll Device</a></p>
      </div>
      <div class="hub-card">
        <span class="category">⚡ DevBox Setup</span>
        <p>Gold Standard Config: <a href="/static/setup-devbox.sh">Download Script</a></p>
        <p>Checksum: <a href="/static/setup-devbox.sh.sha256">SHA-256</a></p>
      </div>
      <p class="status">Server Status: Active | Zero Trust Verified</p>
    </body>
    </html>
  `);
});

app.get('/download', (req, res) => {
  res.send(`
    <!DOCTYPE html>
    <html lang="en">
    <head>
      <meta charset="UTF-8">
      <title>StormRaven OS Downloads</title>
      <style>
        body { background: #0a0a0a; color: #e0e0e0; font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, Helvetica, Arial, sans-serif; padding: 40px; text-align: center; }
        .download-grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(300px, 1fr)); gap: 20px; max-width: 1000px; margin: 40px auto; }
        .card { background: #1a1a1a; border: 1px solid #333; border-radius: 12px; padding: 20px; text-align: left; box-shadow: 0 4px 12px rgba(0,0,0,0.5); }
        a { color: #00ffcc; text-decoration: none; font-weight: bold; }
        h1 { color: #fff; }
      </style>
    </head>
    <body>
      <h1>StormRaven OS Delivery</h1>
      <div class="download-grid">
        <div class="card">
          <h3>Ubuntu 26.04 Desktop</h3>
          <p>The Infinity Protocol build.</p>
          <a href="/file/ubuntu">Download ISO</a>
        </div>
        <div class="card">
          <h3>Windows 11 Edition</h3>
          <p>Sovereign Windows implementation.</p>
          <a href="/file/win11">Download ISO</a>
        </div>
        <div class="card">
          <h3>Tiny 32-Bit UEFI</h3>
          <p>Optimized for Surface 3 / Legacy hardware.</p>
          <a href="/file/tiny">Download ISO</a>
        </div>
      </div>
    </body>
    </html>
  `);
});


app.listen(port, () => {
  console.log('Webserver listening on port ' + port);
});
