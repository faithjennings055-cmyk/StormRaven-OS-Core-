namespace StormRaven.Kernel.Ipc
{
    /// <summary>
    /// Named-pipe IPC server — NOT_IMPLEMENTED.
    /// Start()/Stop() are no-ops; there is currently no named-pipe IPC
    /// surface. Do not advertise one until this is implemented.
    /// </summary>
    public sealed class PipeServer
    {
        public const string Status = "NOT_IMPLEMENTED";

        public void Start() { /* NOT_IMPLEMENTED: no pipe is created. */ }
        public void Stop() { /* NOT_IMPLEMENTED: nothing to stop. */ }
    }
}
