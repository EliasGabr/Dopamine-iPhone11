//
//  DOTrollminusDeployer.h
//  Trollminus Installer
//
//  Drops the patched TrollStore.app into /var/jb/Applications and makes it
//  trustcached + registered, so it behaves like a normal rootless jailbreak app.
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

extern NSString *const TMAppsDir;
extern NSString *const TMAppBundleName;
extern NSString *const TMMarkerExt;

@interface DOTrollminusDeployer : NSObject

+ (NSString *)installedAppPath;
+ (BOOL)isDeployed;
+ (nullable NSString *)deployedVersion;
+ (NSError *)deployWithProgress:(nullable void (^)(NSString *message))progress;
+ (NSError *)deployFromTar:(NSString *)tarPath progress:(nullable void (^)(NSString *message))progress;

@end

NS_ASSUME_NONNULL_END
