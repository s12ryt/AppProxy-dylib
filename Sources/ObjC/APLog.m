// APLog.m — 診斷 log 實作
//   APLogSetPath / APLogPath / APLog   見 APLog.h
#import "APLog.h"

#import "APConfig.h"

#include <time.h>

static const unsigned long long AP_LOG_MAX_BYTES = 32768;
static NSString *sPath;

void APLogSetPath(NSString *path) {
    sPath = path;
}

NSString *APLogPath(void) {
    return sPath ?: [[[APConfig configPathBesideImage] stringByDeletingLastPathComponent] stringByAppendingPathComponent:@"AppProxy.log"];
}

void APLog(NSString *format, ...) {
    va_list args;
    va_start(args, format);
    NSString *message = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    char stamp[16];
    time_t now = time(NULL);
    strftime(stamp, sizeof stamp, "%H:%M:%S", localtime(&now));
    NSData *line = [[NSString stringWithFormat:@"[%s] %@\n", stamp, message] dataUsingEncoding:NSUTF8StringEncoding];
    NSString *path = APLogPath();
    NSFileManager *fm = NSFileManager.defaultManager;
    @synchronized (path) {
        BOOL exists = [fm fileExistsAtPath:path];
        unsigned long long size = exists ? [[fm attributesOfItemAtPath:path error:nil] fileSize] : 0;
        if (size >= AP_LOG_MAX_BYTES && [fm removeItemAtPath:path error:nil]) exists = NO;
        if (!exists && ![fm createFileAtPath:path contents:nil attributes:nil]) return;
        NSFileHandle *handle = [NSFileHandle fileHandleForWritingAtPath:path];
        [handle seekToEndOfFile];
        [handle writeData:line];
        [handle closeFile];
    }
}
