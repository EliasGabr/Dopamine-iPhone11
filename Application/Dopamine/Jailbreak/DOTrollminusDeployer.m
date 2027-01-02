//
//  DOTrollminusDeployer.m
//  Trollminus Installer
//

#import "DOTrollminusDeployer.h"
#import "DOBootstrapper.h"
#import "DOEnvironmentManager.h"
#import "DOUIManager.h"
#import <libjailbreak/util.h>
#import <libjailbreak/trustcache.h>
#import <libjailbreak/trustcache_fs.h>
#import <sys/stat.h>
#import <unistd.h>
#import <errno.h>

NSString *const TMAppsDir = @"/var/jb/Applications";
NSString *const TMAppBundleName = @"TrollStore.app";
NSString *const TMMarkerExt = @".trollminus";

static NSString *const TMActiveMarker = @"_TrollStore";

@implementation DOTrollminusDeployer

+ (NSString *)installedAppPath
{
    return [TMAppsDir stringByAppendingPathComponent:TMAppBundleName];
}

+ (BOOL)isDeployed
{
    return [[NSFileManager defaultManager] fileExistsAtPath:[[self installedAppPath] stringByAppendingPathComponent:@"Info.plist"]];
}

+ (NSString *)deployedVersion
{
    NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:[[self installedAppPath] stringByAppendingPathComponent:@"Info.plist"]];
    return info[@"CFBundleShortVersionString"] ?: info[@"CFBundleVersion"];
}

+ (NSError *)errorWithMessage:(NSString *)message
{
    return [NSError errorWithDomain:bootstrapErrorDomain code:BootstrapErrorCodeFailedFinalising userInfo:@{NSLocalizedDescriptionKey : message}];
}

static BOOL tmIsMachO(NSString *path)
{
    FILE *f = fopen(path.fileSystemRepresentation, "rb");
    if (!f) return NO;
    uint32_t magic = 0;
    if (fread(&magic, sizeof(magic), 1, f) != 1) { fclose(f); return NO; }
    fclose(f);
    return magic == 0xfeedface || magic == 0xfeedfacf || magic == 0xbebafeca || magic == 0xcafebabe || magic == 0xcffaedfe || magic == 0xcefaedfe;
}

static void tmFixModesChown(NSString *rootPath)
{
    NSFileManager *fm = [NSFileManager defaultManager];
    chown(rootPath.fileSystemRepresentation, 501, 501);
    chmod(rootPath.fileSystemRepresentation, 0755);
    NSDirectoryEnumerator *en = [fm enumeratorAtURL:[NSURL fileURLWithPath:rootPath] includingPropertiesForKeys:nil options:0 errorHandler:nil];
    NSURL *url;
    while ((url = [en nextObject])) {
        NSString *path = url.path;
        chown(path.fileSystemRepresentation, 501, 501);
        BOOL isDir = NO;
        [fm fileExistsAtPath:path isDirectory:&isDir];
        if (isDir || tmIsMachO(path)) {
            chmod(path.fileSystemRepresentation, 0755);
        } else {
            chmod(path.fileSystemRepresentation, 0644);
        }
    }
}

+ (NSError *)deployWithProgress:(void (^)(NSString *))progress
{
    NSString *tarPath = [[NSBundle mainBundle].bundlePath stringByAppendingPathComponent:@"TrollStore.tar"];
    return [self deployFromTar:tarPath progress:progress];
}

+ (NSError *)deployFromTar:(NSString *)tarPath progress:(void (^)(NSString *))progress
{
    NSFileManager *fm = [NSFileManager defaultManager];

    if (![fm fileExistsAtPath:tarPath]) {
        return [self errorWithMessage:@"Bundled TrollStore.tar is missing from the app bundle"];
    }

    if (progress) progress(@"Extracting TrollStore");
    NSString *staging = [NSTemporaryDirectory() stringByAppendingPathComponent:@"trollminus-deploy"];
    [fm removeItemAtPath:staging error:nil];
    if (![fm createDirectoryAtPath:staging withIntermediateDirectories:YES attributes:nil error:nil]) {
        return [self errorWithMessage:@"Failed to create staging directory for TrollStore"];
    }
    int extractResult = libarchive_unarchive(tarPath.fileSystemRepresentation, staging.fileSystemRepresentation);
    if (extractResult != 0) {
        return [self errorWithMessage:[NSString stringWithFormat:@"Failed to extract TrollStore.tar (libarchive %d)", extractResult]];
    }

    NSString *stagedApp = [staging stringByAppendingPathComponent:TMAppBundleName];
    if (![fm fileExistsAtPath:[stagedApp stringByAppendingPathComponent:@"Info.plist"]]) {
        return [self errorWithMessage:@"TrollStore.tar does not contain a TrollStore.app bundle"];
    }

    NSString *destApp = [self installedAppPath];
    NSString *markerPath = [destApp stringByAppendingString:TMMarkerExt];
    __block int deployFail = 0;
    __block int deployErrno = 0;

    if (progress) progress(@"Installing TrollStore into /var/jb/Applications");
    [[DOEnvironmentManager sharedManager] runAsRoot:^{
        [[DOEnvironmentManager sharedManager] runUnsandboxed:^{
            mkdir(TMAppsDir.fileSystemRepresentation, 0755);
            chown(TMAppsDir.fileSystemRepresentation, 501, 501);

            [fm removeItemAtPath:destApp error:nil];
            [fm removeItemAtPath:markerPath error:nil];

            if (![fm moveItemAtPath:stagedApp toPath:destApp error:nil]) {
                if (![fm copyItemAtPath:stagedApp toPath:destApp error:nil]) {
                    deployErrno = errno;
                    deployFail = 1;
                    return;
                }
            }

            tmFixModesChown(destApp);

            NSData *markerData = [TMActiveMarker dataUsingEncoding:NSUTF8StringEncoding];
            if (![markerData writeToFile:markerPath atomically:YES]) {
                deployErrno = errno;
                deployFail = 2;
                return;
            }
            chown(markerPath.fileSystemRepresentation, 501, 501);
            chmod(markerPath.fileSystemRepresentation, 0644);
        }];
    }];

    if (deployFail == 1) {
        return [self errorWithMessage:[NSString stringWithFormat:@"Failed to copy TrollStore.app into /var/jb/Applications (%s)", strerror(deployErrno)]];
    }
    if (deployFail == 2) {
        return [self errorWithMessage:[NSString stringWithFormat:@"Failed to write the Trollminus marker (%s)", strerror(deployErrno)]];
    }

    if (progress) progress(@"Trustcaching TrollStore binaries");
    int tcResult = jb_trustcache_add_directory(destApp.fileSystemRepresentation, true);
    if (tcResult != 0) {
        return [self errorWithMessage:[NSString stringWithFormat:@"Failed trusting TrollStore binaries: %d", tcResult]];
    }

    if (progress) progress(@"Registering TrollStore");
    __block int uicacheResult = -1;
    for (int attempt = 0; attempt < 3 && uicacheResult != 0; attempt++) {
        [[DOEnvironmentManager sharedManager] runAsRoot:^{
            [[DOEnvironmentManager sharedManager] runUnsandboxed:^{
                uicacheResult = exec_cmd(JBROOT_PATH("/usr/bin/uicache"), "-a", NULL);
            }];
        }];
        if (uicacheResult != 0) usleep(500 * 1000);
    }

    [fm removeItemAtPath:staging error:nil];

    if (uicacheResult != 0) {
        return [self errorWithMessage:[NSString stringWithFormat:@"TrollStore is in /var/jb/Applications but uicache returned %d; respring and open TrollStore manually", uicacheResult]];
    }

    if (progress) progress(@"TrollStore installed to /var/jb/Applications");
    return nil;
}

@end
