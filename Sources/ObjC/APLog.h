// APLog.h — 診斷 log（iOS 實機看不到 NSLog，改寫檔案）
//   APLogSetPath   指定 log 路徑（nil = dylib 旁 AppProxy.log）
//   APLogPath      目前 log 路徑
//   APLog          追加一行（含時間戳），超過上限時重新開檔
#import <Foundation/Foundation.h>

void APLogSetPath(NSString *path);
NSString *APLogPath(void);
void APLog(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);
