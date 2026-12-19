// APLog.m — 診斷 log 實作
//   APLogSetPath / APLogPath / APLog   見 APLog.h；寫入走 O_APPEND，LC 主行程與 guest 行程同寫一檔不互相覆蓋
#import "APLog.h"

#import "APConfig.h"

#import <os/lock.h>

#include <errno.h>
#include <fcntl.h>
#include <time.h>
#include <unistd.h>

static const unsigned long long AP_LOG_MAX_BYTES = 32768;
static NSString *sPath;
static os_unfair_lock sLock = OS_UNFAIR_LOCK_INIT;

void APLogSetPath(NSString *path) {
    sPath = path;
}

NSString *APLogPath(void) {
    if (sPath) return sPath;
    static NSString *sDefault; // 穩定的物件，而非每次新建
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        sDefault = [[[APConfig configPathBesideImage] stringByDeletingLastPathComponent] stringByAppendingPathComponent:@"AppProxy.log"];
    });
    return sDefault;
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
    os_unfair_lock_lock(&sLock);
    NSString *path = APLogPath();
    NSFileManager *fm = NSFileManager.defaultManager;
    if ([[fm attributesOfItemAtPath:path error:nil] fileSize] >= AP_LOG_MAX_BYTES) [fm removeItemAtPath:path error:nil];
    int fd = open(path.fileSystemRepresentation, O_WRONLY | O_APPEND | O_CREAT, 0644);
    if (fd >= 0) {
        const char *p = line.bytes;
        size_t left = line.length;
        while (left) {
            ssize_t w = write(fd, p, left);
            if (w < 0 && errno == EINTR) continue;
            if (w <= 0) break;
            p += w, left -= (size_t)w;
        }
        close(fd);
    }
    os_unfair_lock_unlock(&sLock);
}
