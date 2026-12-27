/*
 * sweetplugins: register an app bundle with LaunchServices TOGETHER WITH its app extensions.
 *
 *   sweetplugins -n /Applications/Weather.app    show what would be registered, change nothing
 *   sweetplugins /Applications/Weather.app       register
 *
 * Bergamota's sweetuicache registers the app alone (no _LSBundlePlugins), so on iOS 26 none of the widgets, controls and
 * other extensions inside /Applications existed for the system: home-screen widgets stayed on their placeholder and Control
 * Center had no Camera, Calculator or Scanner control. Same record as sweetuicache for the app, plus one per extension.
 */
#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <stdio.h>
#include <string.h>

@interface LSApplicationWorkspace : NSObject
+ (instancetype)defaultWorkspace;
- (BOOL)registerApplicationDictionary:(NSDictionary *)dict;
@end

/* the bundle's signed entitlements and signing identifier (Security's SPI on iOS); nil when it has none */
static NSDictionary *
signing_info(NSString *path)
{
	static int (*create)(CFURLRef, uint32_t, CFDictionaryRef, CFTypeRef *);
	static int (*copy)(CFTypeRef, uint32_t, CFDictionaryRef *);
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		void *h = dlopen("/System/Library/Frameworks/Security.framework/Security", RTLD_NOW);
		create = h ? dlsym(h, "SecStaticCodeCreateWithPathAndAttributes") : NULL;
		copy = h ? dlsym(h, "SecCodeCopySigningInformation") : NULL;
	});
	if (create == NULL || copy == NULL) return nil;
	CFTypeRef code = NULL;
	if (create((__bridge CFURLRef)[NSURL fileURLWithPath:path], 0, NULL, &code) != 0 || code == NULL) return nil;
	CFDictionaryRef info = NULL;
	int rc = copy(code, 1 << 2 /* kSecCSRequirementInformation */, &info);
	CFRelease(code);
	return rc == 0 ? CFBridgingRelease(info) : nil;
}

static NSMutableDictionary *
record(NSString *path, NSString *type)
{
	NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:[path stringByAppendingPathComponent:@"Info.plist"]];
	NSString *bid = info[@"CFBundleIdentifier"];
	if (![bid isKindOfClass:[NSString class]]) return nil;
	NSMutableDictionary *d = [@{
		@"ApplicationType": type,
		@"CFBundleIdentifier": bid,
		@"CodeInfoIdentifier": bid,
		@"CompatibilityState": @0,
		@"IsDeletable": @NO,
		@"Path": path,
		@"SignerOrganization": @"Apple Inc.",
		@"SignerIdentity": @"Apple iPhone OS Application Signing",
	} mutableCopy];
	NSDictionary *sign = signing_info(path);
	if ([sign[@"entitlements-dict"] isKindOfClass:[NSDictionary class]]) d[@"Entitlements"] = sign[@"entitlements-dict"];
	if ([sign[@"identifier"] isKindOfClass:[NSString class]]) d[@"CodeInfoIdentifier"] = sign[@"identifier"];
	return d;
}

int
main(int argc, char **argv)
{
	@autoreleasepool {
		int dry = argc == 3 && strcmp(argv[1], "-n") == 0;
		if (argc != 2 && !dry) {
			fprintf(stderr, "usage: sweetplugins [-n] /Applications/App.app\n");
			return 2;
		}
		NSString *path = [[NSString stringWithUTF8String:argv[argc - 1]] stringByStandardizingPath];
		NSMutableDictionary *app = record(path, @"System");
		if (app == nil) {
			fprintf(stderr, "sweetplugins: %s has no CFBundleIdentifier\n", path.UTF8String);
			return 1;
		}
		NSString *owner = app[@"CFBundleIdentifier"];
		NSMutableDictionary *plugins = [NSMutableDictionary dictionary];
		for (NSString *dir in @[ @"PlugIns", @"Extensions" ]) {
			NSString *base = [path stringByAppendingPathComponent:dir];
			NSArray *names = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:base error:NULL];
			for (NSString *name in [names sortedArrayUsingSelector:@selector(compare:)]) {
				if (![name.pathExtension isEqualToString:@"appex"]) continue;
				NSMutableDictionary *p = record([base stringByAppendingPathComponent:name], @"PluginKitPlugin");
				if (p == nil) {
					printf("  skipped (no identifier): %s\n", name.UTF8String);
					continue;
				}
				p[@"PluginOwnerBundleID"] = owner;
				plugins[p[@"CFBundleIdentifier"]] = p;
				printf("  %s %s (%lu entitlements)\n", dir.UTF8String, [p[@"CFBundleIdentifier"] UTF8String],
				       (unsigned long)[p[@"Entitlements"] count]);
			}
		}
		app[@"_LSBundlePlugins"] = plugins;
		printf("%s: %lu extensions, %lu entitlements\n", owner.UTF8String, (unsigned long)plugins.count,
		       (unsigned long)[app[@"Entitlements"] count]);
		if (dry) return 0;
		dlopen("/System/Library/Frameworks/MobileCoreServices.framework/MobileCoreServices", RTLD_NOW);
		LSApplicationWorkspace *w = [NSClassFromString(@"LSApplicationWorkspace") defaultWorkspace];
		if (w == nil) {
			fprintf(stderr, "sweetplugins: LSApplicationWorkspace not found\n");
			return 1;
		}
		BOOL ok = [w registerApplicationDictionary:app];
		printf("register %s -> %s\n", owner.UTF8String, ok ? "ok" : "FAILED");
		return ok ? 0 : 1;
	}
}
