#import "LauncherPreferences.h"
#import "PLProfiles.h"
#import "utils.h"

static PLProfiles* current;
NSNotificationName const PLProfilesDidChangeNotification = @"PLProfilesDidChange";

@interface PLProfiles()
@end

@implementation PLProfiles

+ (id)defaultProfiles {
    return @{
        @"profiles": @{
            @"(Default)": @{
                @"name": @"(Default)",
                @"lastVersionId": @"latest-release"
            }
        },
        @"selectedProfile": @"(Default)"
    }.mutableCopy;
}

+ (NSString *)defaultGameDirectoryForProfileName:(NSString *)name versionID:(NSString *)versionID {
    NSString *version = [versionID.lowercaseString stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSString *type = @"vanilla";
    if ([version hasPrefix:@"fabric-loader-"]) type = @"fabric";
    else if ([version hasPrefix:@"quilt-loader-"]) type = @"quilt";
    else if ([version containsString:@"neoforge"] || [version hasPrefix:@"neoforge-"]) type = @"neoforge";
    else if ([version containsString:@"forge"] || [version hasPrefix:@"forge-"]) type = @"forge";
    NSString *folder = [name.lowercaseString stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    folder = [folder stringByReplacingOccurrencesOfString:@" " withString:@"_"];
    NSCharacterSet *invalid = [[NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyz0123456789-_"] invertedSet];
    folder = [[folder componentsSeparatedByCharactersInSet:invalid] componentsJoinedByString:@"_"];
    while ([folder containsString:@"__"]) folder = [folder stringByReplacingOccurrencesOfString:@"__" withString:@"_"];
    folder = [folder stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"_-"]];
    if (!folder.length) folder = @"instance";
    return [NSString stringWithFormat:@"%@/%@", type, folder];
}

+ (PLProfiles *)current {
    if (!current) {
        [self updateCurrent];
    }
    return current;
}

+ (void)updateCurrent {
    current = [[PLProfiles alloc] initWithCurrentInstance];
    [NSNotificationCenter.defaultCenter postNotificationName:PLProfilesDidChangeNotification object:current];
}

+ (id)profile:(NSMutableDictionary *)profile resolveKey:(id)key {
    NSString *value = profile[key];
    if (value.length > 0) {
        //NSDebugLog(@"[PLProfiles] Applying %@: \"%@\"", key, value);
        return value;
    }

    NSDictionary *valueDefaults = @{
        @"javaVersion": @"0",
        @"gameDir": @"."
    };
    if (valueDefaults[key]) {
        return valueDefaults[key];
    }

    NSDictionary *prefDefaults = @{
        @"defaultTouchCtrl": @"control.default_ctrl",
        @"defaultGamepadCtrl": @"control.default_gamepad_ctrl",
        @"javaArgs": @"java.java_args",
        @"renderer": @"video.renderer"
    };
    return getPrefObject(prefDefaults[key]);
}

+ (id)resolveKeyForCurrentProfile:(id)key {
    return [self profile:self.current.selectedProfile resolveKey:key];
}

- (id)initWithCurrentInstance {
    self = [super init];
    self.profilePath = [@(getenv("GAME_DIR")) stringByAppendingPathComponent:@"launcher_profiles.json"];
    self.profileDict = parseJSONFromFile(self.profilePath);
    if (self.profileDict[@"NSErrorObject"]) {
        self.profileDict = PLProfiles.defaultProfiles;
        [self save];
    }

    NSMutableDictionary *profiles = [self.profileDict[@"profiles"] mutableCopy];
    BOOL migratedGameDirectories = NO;
    for (NSString *key in profiles.allKeys) {
        id rawProfile = profiles[key];
        if (![rawProfile isKindOfClass:NSDictionary.class]) continue;
        NSMutableDictionary *profile = [rawProfile mutableCopy];
        NSString *gameDirectory = [profile[@"gameDir"] isKindOfClass:NSString.class] ? profile[@"gameDir"] : nil;
        if (!gameDirectory.length || [gameDirectory isEqualToString:@"."]) {
            NSString *profileName = [profile[@"name"] isKindOfClass:NSString.class] ? profile[@"name"] : key;
            NSString *versionID = [profile[@"lastVersionId"] isKindOfClass:NSString.class] ? profile[@"lastVersionId"] : @"latest-release";
            profile[@"gameDir"] = [PLProfiles defaultGameDirectoryForProfileName:profileName versionID:versionID];
            profiles[key] = profile;
            migratedGameDirectories = YES;
        }
    }
    if (migratedGameDirectories) {
        self.profileDict[@"profiles"] = profiles;
        [self save];
    }

    return self;
}

- (id)profiles {
    return self.profileDict[@"profiles"];
}

- (id)selectedProfile {
    return self.profiles[self.selectedProfileName];
}

- (NSString *)selectedProfileName {
    return (id)self.profileDict[@"selectedProfile"];
}

- (void)setSelectedProfileName:(NSString *)name {
    self.profileDict[@"selectedProfile"] = (id)name;
    [self save];
    [NSNotificationCenter.defaultCenter postNotificationName:PLProfilesDidChangeNotification object:self];
}

- (void)save {
    saveJSONToFile(self.profileDict, self.profilePath);
}

@end
