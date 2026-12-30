#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <mach/mach.h>
#import <mach/task_info.h>
#import <os/log.h>

// Diagnostic only: this records app-run-loop callbacks, memory and thermal state.
// It does NOT hook or modify GTA V's Metal renderer or graphics settings.
@interface GTAVPerfProbe : NSObject
@property(nonatomic, strong) CADisplayLink *displayLink;
@property(nonatomic, copy) NSString *logPath;
@property(nonatomic, assign) CFTimeInterval sampleStart;
@property(nonatomic, assign) NSUInteger callbackCount;
- (void)start;
@end

@implementation GTAVPerfProbe

- (instancetype)init {
    self = [super init];
    if (self) {
        NSString *documents = [NSHomeDirectory() stringByAppendingPathComponent:@"Documents"];
        [[NSFileManager defaultManager] createDirectoryAtPath:documents
                                  withIntermediateDirectories:YES
                                                   attributes:nil
                                                        error:nil];
        _logPath = [documents stringByAppendingPathComponent:@"GTAVPerfProbe.log"];
    }
    return self;
}

- (void)writeLine:(NSString *)message {
    NSString *line = [NSString stringWithFormat:@"%@ %@\n", [NSDate date], message];
    NSData *data = [line dataUsingEncoding:NSUTF8StringEncoding];
    NSFileManager *fm = [NSFileManager defaultManager];

    NSDictionary *attributes = [fm attributesOfItemAtPath:self.logPath error:nil];
    if ([attributes fileSize] > 512 * 1024) {
        [fm removeItemAtPath:self.logPath error:nil];
    }

    if (![fm fileExistsAtPath:self.logPath]) {
        [data writeToFile:self.logPath atomically:YES];
    } else {
        NSFileHandle *handle = [NSFileHandle fileHandleForWritingAtPath:self.logPath];
        if (handle) {
            [handle seekToEndOfFile];
            [handle writeData:data];
            [handle closeFile];
        }
    }

    os_log_with_type(OS_LOG_DEFAULT, OS_LOG_TYPE_INFO,
                     "[GTAVPerfProbe] %{public}@", message);
}

- (NSUInteger)residentMemoryMB {
    mach_task_basic_info_data_t info;
    mach_msg_type_number_t count = MACH_TASK_BASIC_INFO_COUNT;
    kern_return_t result = task_info(mach_task_self(),
                                     MACH_TASK_BASIC_INFO,
                                     (task_info_t)&info,
                                     &count);
    if (result != KERN_SUCCESS) return 0;
    return (NSUInteger)(info.resident_size / (1024 * 1024));
}

- (NSInteger)thermalState {
    if (@available(iOS 11.0, *)) {
        return (NSInteger)NSProcessInfo.processInfo.thermalState;
    }
    return -1;
}

- (void)start {
    NSString *process = NSProcessInfo.processInfo.processName ?: @"unknown";
    [self writeLine:[NSString stringWithFormat:
                     @"LOADED process=%@ pid=%d log=%@",
                     process, getpid(), self.logPath]];
    [self writeLine:[NSString stringWithFormat:
                     @"INITIAL resident_memory_mb=%lu thermal_state=%ld",
                     (unsigned long)[self residentMemoryMB],
                     (long)[self thermalState]]];

    self.displayLink = [CADisplayLink displayLinkWithTarget:self
                                                   selector:@selector(onDisplayLink:)];
    [self.displayLink addToRunLoop:NSRunLoop.mainRunLoop
                           forMode:NSRunLoopCommonModes];
}

- (void)onDisplayLink:(CADisplayLink *)link {
    CFTimeInterval now = link.timestamp;
    if (self.sampleStart == 0) {
        self.sampleStart = now;
        self.callbackCount = 0;
    }

    self.callbackCount++;
    CFTimeInterval elapsed = now - self.sampleStart;
    if (elapsed < 5.0) return;

    double callbackRate = elapsed > 0
        ? (double)self.callbackCount / elapsed : 0.0;
    double averageIntervalMs = self.callbackCount > 0
        ? elapsed * 1000.0 / (double)self.callbackCount : 0.0;

    [self writeLine:[NSString stringWithFormat:
                     @"SAMPLE window_s=%.1f displaylink_callback_rate=%.1f_per_s avg_callback_interval_ms=%.2f resident_memory_mb=%lu thermal_state=%ld",
                     elapsed,
                     callbackRate,
                     averageIntervalMs,
                     (unsigned long)[self residentMemoryMB],
                     (long)[self thermalState]]];

    self.sampleStart = now;
    self.callbackCount = 0;
}

@end

static GTAVPerfProbe *gGTAVPerfProbe = nil;

%ctor {
    @autoreleasepool {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (gGTAVPerfProbe == nil) {
                gGTAVPerfProbe = [[GTAVPerfProbe alloc] init];
                [gGTAVPerfProbe start];
            }
        });
    }
}
