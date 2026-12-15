using System;
using System.IO;
using StormRaven.Kernel.Ipc;
using StormRaven.Kernel.Storage;

namespace StormRaven.Kernel
{
    class Program
    {
        static void Main(string[] args)
        {
            Console.WriteLine("StormRaven Kernel (Native) initialized.");

            // Bifrost Gateway — HTTP bridge for remote companions
            // (StormRaven iOS app). NOTE: named-pipe IPC (Ipc/PipeServer.cs)
            // is NOT_IMPLEMENTED; this gateway is the only IPC surface.
            //   http://localhost:8787/health   full route table in Ipc/BifrostGateway.cs
            // Set STORMRAVEN_NO_GATEWAY=1 to run the kernel headless without it.
            if (Environment.GetEnvironmentVariable("STORMRAVEN_NO_GATEWAY") != "1")
            {
                var port = int.TryParse(Environment.GetEnvironmentVariable("STORMRAVEN_GATEWAY_PORT"), out var p) ? p : BifrostGateway.DefaultPort;
                string? dbPath = Environment.GetEnvironmentVariable("STORMRAVEN_DB");
                dbPath ??= Path.Combine(AppContext.BaseDirectory, "stormraven.db");

                var db = new StormRavenDb(dbPath);
                var schema = File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "Schema.sql"));
                var gateway = new BifrostGateway(port, db, schema);
                gateway.Start();
                Console.WriteLine($"Bifrost Gateway listening on http://localhost:{port}  (mobile bridge sr.bridge.mobile.v1)");
            }

            Console.WriteLine("To run Hybrid Kernel, execute 'python StormRaven.Python/odin.py'");

            // Block forever: the gateway listener runs on background threads, so
            // returning from Main would exit the process and systemd (Restart=always)
            // would restart it in an endless activating/inactive loop (issue #52).
            var done = new ManualResetEventSlim(false);
            Console.CancelKeyPress += (_, e) => { e.Cancel = true; done.Set(); };
            AppDomain.CurrentDomain.ProcessExit += (_, _) => done.Set();
            done.Wait();
        }
    }
}
