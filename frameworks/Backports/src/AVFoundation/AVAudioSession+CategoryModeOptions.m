#import <AVFoundation/AVFoundation.h>

@implementation AVAudioSession (RevenantCategoryModeOptions)

- (BOOL)setCategory:(AVAudioSessionCategory)category mode:(AVAudioSessionMode)mode options:(AVAudioSessionCategoryOptions)options error:(NSError **)outError
{
    AVAudioSessionCategory previousCategory = self.category;
    AVAudioSessionCategoryOptions previousOptions = self.categoryOptions;

    BOOL categoryOK = [self setCategory:category withOptions:options error:outError];
    if (!categoryOK)
        return NO;

    AVAudioSessionCategoryOptions dropped = options & ~self.categoryOptions;
    if (dropped != 0) {
        [self setCategory:previousCategory withOptions:previousOptions error:NULL];
        if (outError)
            *outError = [NSError errorWithDomain:NSOSStatusErrorDomain
                                            code:AVAudioSessionErrorCodeBadParam
                                        userInfo:@{NSLocalizedDescriptionKey:
                                            [NSString stringWithFormat:@"iOS 6 does not apply category option bits 0x%lx", (unsigned long)dropped]}];
        return NO;
    }

    NSError *modeError = nil;
    BOOL modeOK = [self setMode:mode error:&modeError];
    if (!modeOK && outError)
        *outError = modeError;
    return modeOK;
}

@end
