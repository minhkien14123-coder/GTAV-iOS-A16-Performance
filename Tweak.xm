#import <Foundation/Foundation.h>
#import <os/log.h>

// Diagnostic-only starter. This does not modify GTA V rendering or game memory.
%ctor {
    @autoreleasepool {
        NSString *process = NSProcessInfo.processInfo.processName ?: @"unknown";
        os_log_with_type(OS_LOG_DEFAULT, OS_LOG_TYPE_INFO,
                         "[GTAVPerfProbe] Loaded in process: %{public}@",
                         process);

        if (@available(iOS 11.0, *)) {
            NSProcessInfoThermalState state = NSProcessInfo.processInfo.thermalState;
            os_log_with_type(OS_LOG_DEFAULT, OS_LOG_TYPE_INFO,
                             "[GTAVPerfProbe] Initial thermal state: %ld",
                             (long)state);
        }
    }
}
