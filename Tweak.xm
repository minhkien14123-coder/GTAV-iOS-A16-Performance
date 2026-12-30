#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <mach/mach.h>
#import <mach/task_info.h>
#import <os/log.h>
#import <objc/runtime.h>
#import <atomic>
#import <cstring>

// Diagnostic probe. Metal present calls are a render-submission proxy, not
// guaranteed displayed FPS. No graphics settings or rendering parameters change.
static std::atomic<unsigned long long> gMetalPresentCalls(0);
static NSMutableDictionary *gOriginalPresentIMPs = nil;

static NSString *GTAVIMPKey(Class cls, SEL selector) {
    return [NSString stringWithFormat:@"%p:%s", cls, sel_getName(selector)];
}

static IMP GTAVOriginalIMP(id object, SEL selector) {
    Class cls = object_getClass(object);
    while (cls) {
        NSValue *stored = gOriginalPresentIMPs[GTAVIMPKey(cls, selector)];
        IMP imp = NULL;
        if (stored) { [stored getValue:&imp]; }
        if (imp) return imp;
        cls = class_getSuperclass(cls);
    }
    return NULL;
}

static void GTAVPresentDrawableHook(id self, SEL _cmd, id drawable) {
    gMetalPresentCalls.fetch_add(1, std::memory_order_relaxed);
    IMP original = GTAVOriginalIMP(self, _cmd);
    if (original) ((void (*)(id, SEL, id))original)(self, _cmd, drawable);
}

static void GTAVInstallMetalPresentProbe(void) {
    if (!gOriginalPresentIMPs) gOriginalPresentIMPs = [NSMutableDictionary dictionary];

    int classCount = objc_getClassList(NULL, 0);
    if (classCount <= 0) return;
    Class *classes = (Class *)calloc((size_t)classCount, sizeof(Class));
    if (!classes) return;
    classCount = objc_getClassList(classes, classCount);

    SEL selector = @selector(presentDrawable:);
    NSUInteger installed = 0;
    for (int i = 0; i < classCount; i++) {
        Class cls = classes[i];
        const char *className = class_getName(cls);
        if (!className || (!strstr(className, "CommandBuffer") &&
                           !strstr(className, "MetalCommand"))) continue;

        unsigned int methodCount = 0;
        Method *methods = class_copyMethodList(cls, &methodCount);
        for (unsigned int j = 0; j < methodCount; j++) {
            Method method = methods[j];
            if (method_getName(method) != selector) continue;
            IMP original = method_getImplementation(method);
            if (!original) continue;
            gOriginalPresentIMPs[GTAVIMPKey(cls, selector)] = [NSValue value:&original withObjCType:@encode(IMP)];
            method_setImplementation(method, (IMP)GTAVPresentDrawableHook);
            installed++;
        }
        free(methods);
    }
    free(classes);

    os_log_with_type(OS_LOG_DEFAULT, OS_LOG_TYPE_INFO,
                     "[GTAVPerfProbe] Metal present hook classes=%lu",
                     (unsigned long)installed);
}

@interface GTAVPerfProbe : NSObject
@property(nonatomic, strong) CADisplayLink *displayLink;
@property(nonatomic, copy) NSString *logPath;
@property(nonatomic, assign) CFTimeInterval sampleStart;
@property(nonatomic, assign) NSUInteger callbackCount;
@property(nonatomic, assign) unsigned long long lastMetalPresentCount;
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
    if ([attributes fileSize] > 512 * 1024) [fm removeItemAtPath:self.logPath error:nil];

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
    if (task_info(mach_task_self(), MACH_TASK_BASIC_INFO,
                  (task_info_t)&info, &count) != KERN_SUCCESS) return 0;
    return (NSUInteger)(info.resident_size / (1024 * 1024));
}

- (NSInteger)thermalState {
    if (@available(iOS 11.0, *)) return (NSInteger)NSProcessInfo.processInfo.thermalState;
    return -1;
}

- (void)start {
    NSString *process = NSProcessInfo.processInfo.processName ?: @"unknown";
    [self writeLine:[NSString stringWithFormat:@"LOADED process=%@ pid=%d log=%@",
                     process, getpid(), self.logPath]];
    [self writeLine:[NSString stringWithFormat:@"INITIAL resident_memory_mb=%lu thermal_state=%ld",
                     (unsigned long)[self residentMemoryMB], (long)[self thermalState]]];

    GTAVInstallMetalPresentProbe();
    self.lastMetalPresentCount = gMetalPresentCalls.load(std::memory_order_relaxed);

    self.displayLink = [CADisplayLink displayLinkWithTarget:self
                                                   selector:@selector(onDisplayLink:)];
    [self.displayLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

- (void)onDisplayLink:(CADisplayLink *)link {
    CFTimeInterval now = link.timestamp;
    if (self.sampleStart == 0) {
        self.sampleStart = now;
        self.callbackCount = 0;
        return;
    }

    self.callbackCount++;
    CFTimeInterval elapsed = now - self.sampleStart;
    if (elapsed < 5.0) return;

    unsigned long long presentTotal = gMetalPresentCalls.load(std::memory_order_relaxed);
    unsigned long long presentDelta = presentTotal - self.lastMetalPresentCount;
    double presentRate = elapsed > 0 ? (double)presentDelta / elapsed : 0.0;
    double callbackRate = elapsed > 0 ? (double)self.callbackCount / elapsed : 0.0;
    double presentIntervalMs = presentDelta > 0 ? elapsed * 1000.0 / (double)presentDelta : 0.0;

    [self writeLine:[NSString stringWithFormat:
        @"SAMPLE window_s=%.1f metal_present_calls=%llu metal_present_calls_per_s=%.1f avg_present_interval_ms=%.2f displaylink_callback_rate=%.1f_per_s resident_memory_mb=%lu thermal_state=%ld",
        elapsed, presentDelta, presentRate, presentIntervalMs, callbackRate,
        (unsigned long)[self residentMemoryMB], (long)[self thermalState]]];

    self.sampleStart = now;
    self.callbackCount = 0;
    self.lastMetalPresentCount = presentTotal;
}
@end

static GTAVPerfProbe *gGTAVPerfProbe = nil;

%ctor {
    @autoreleasepool {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!gGTAVPerfProbe) {
                gGTAVPerfProbe = [[GTAVPerfProbe alloc] init];
                [gGTAVPerfProbe start];
            }
        });
    }
}
