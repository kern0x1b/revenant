#import "lib/greeter.h"

@implementation Greeter

- (NSString *)greeting
{
    return [NSString stringWithFormat:@"Hello, %@", self.name];
}

@end
