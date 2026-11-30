#import <Foundation/Foundation.h>

@interface Greeter : NSObject

@property(nonatomic, copy) NSString *name;

- (NSString *)greeting;

@end
