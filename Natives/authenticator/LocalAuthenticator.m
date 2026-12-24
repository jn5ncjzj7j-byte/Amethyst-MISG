#import "BaseAuthenticator.h"

@implementation LocalAuthenticator

- (void)loginWithCallback:(Callback)callback {
    NSString *username = self.authData[@"input"];
    NSString *gamertag = self.authData[@"xboxGamertag"];
    if (![username isKindOfClass:NSString.class] || username.length < 3 || username.length > 16 ||
        ![gamertag isKindOfClass:NSString.class] || gamertag.length == 0 || gamertag.length > 32) {
        callback([NSError errorWithDomain:@"AmethystLocalAccount" code:1 userInfo:@{NSLocalizedDescriptionKey: @"Invalid local account details."}], NO);
        return;
    }
    NSString *accountPath = [NSString stringWithFormat:@"%s/accounts/%@.json", getenv("AME_HOME"), username];
    if ([[NSFileManager defaultManager] fileExistsAtPath:accountPath]) {
        callback([NSError errorWithDomain:@"AmethystLocalAccount" code:2 userInfo:@{NSLocalizedDescriptionKey: @"An account with this Minecraft username already exists. Choose another username or remove the existing account first."}], NO);
        return;
    }
    self.authData[@"oldusername"] = username;
    self.authData[@"username"] = username;
    self.authData[@"profileId"] = @"00000000-0000-0000-0000-000000000000";
    self.authData[@"accountType"] = @"local";
    callback(nil, [super saveChanges]);
}

- (void)refreshTokenWithCallback:(Callback)callback {
    callback(nil, YES);
}

@end
