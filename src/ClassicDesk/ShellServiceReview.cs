namespace ClassicDesk;

public static class ShellServiceReview
{
    public static ShellNativeReview Review(this ShellServiceObservation service)
    {
        var startup = service.StartMode switch
        {
            2 => "服务仍设为自动启动，下次开机会重新检查。",
            4 => "自动启动已停用。请先排查原因，再进行开机验证。",
            _ => "请检查服务启动类型。"
        };
        var reason = service.StartupProtection switch
        {
            "running-unverified" or "running-current-session-unverified" or "running-cold-diagnostic-unverified" =>
                ("服务已停止，上次记录仍显示运行", "上次运行没有留下完整的退出记录。请对照系统关机事件和服务日志，单凭此记录无法判断关机原因。"),
            "session-ended" => ("本次临时增强已结束", "原资源管理器进程已退出，临时增强只对该次会话有效。"),
            "runtime-scan-failed" => ("增强服务在运行中停止", "进程扫描未能恢复。请检查服务记录中的 ScanFailures 和同一时段的应用错误。"),
            "shell-crash-loop" => ("检测到连续外壳崩溃", "60 秒内收到至少三次资源管理器或开始菜单崩溃事件。请先检查 Windows 应用程序日志，避免反复加载。"),
            "crash-monitor-lost" or "crash-monitor-unavailable" => ("崩溃监测不可用", "服务无法持续接收应用程序事件，已停止加载。请检查 Windows 事件日志服务。"),
            "engine-conflict" => ("另一个增强引擎正在运行", "请检查是否同时启动了其他 Windhawk 或 ClassicDeskShell 实例。"),
            "verification-failed" => ("开机组件校验失败", "请核对安装文件和配置，保留现有恢复记录。"),
            "failed" => ("上次增强服务运行失败", "请核对 service-state.ini 的 Error 和启动跟踪记录。"),
            "cold-diagnostic-expired" => ("开机验证已过期，增强没有加载", "限时验证在重启前已过期，这不是本次增强崩溃。请使用下一次启动验证。"),
            "compatibility-changed" => ("开机增强已被兼容保护拦截", "Windows 外壳、增强组件或方案已改变，原兼容验收已失效。"),
            "compatibility-unavailable" => ("开机时无法读取完整配置", "系统组件或方案信息读取失败，本次没有加载增强。"),
            "compatibility-unverified" => ("开机增强已被兼容保护拦截", "当前系统与增强方案尚未完成真实验收，本次没有加载增强。"),
            _ => default
        };
        if (reason.Item1 is not null) return new(reason.Item1, reason.Item2 + startup);
        if (service.UpdatePending && service.StartMode != 4)
            return new("开机更新已准备，等待兼容验收",
                "当前桌面仍使用原配置。已保存的方案须通过当前系统的增强兼容验收后才能自动加载。");
        return (service.State, service.StartMode) switch
        {
            (4, 4) => new("本次增强正在运行，开机自动加载已停用",
                "当前会话恢复不会开启自启；下次重启后不会自动加载。需要完成开机验证并保存持续自动加载设置。"),
            (4, 2) => new("增强服务正在运行，下次启动已安排",
                "可以退出设置窗口。请单独检查任务栏和资源管理器效果，保存草稿不会更改开机方案。"),
            (1, 2) => new("服务已停止，仍设为自动启动", "下次开机将检查兼容性。当前不会重启资源管理器。"),
            (1, 4) => new("开机组件已登记，自动加载已停用", "保留安装文件及恢复记录，当前不会自动启动。"),
            (2 or 3, _) => new("开机组件正在启动或停止", "请稍后再检查。"),
            _ => new("尚未确认开机组件状态", "请检查服务状态和启动类型，暂时不要重复切换方案。")
        };
    }
}
