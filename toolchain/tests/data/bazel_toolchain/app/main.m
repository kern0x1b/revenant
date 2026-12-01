#import <UIKit/UIKit.h>

#include <stdint.h>

// The function of the Swift library.
int32_t hello_length(void);

int main(int argc, char *argv[])
{
    @autoreleasepool {
        if (hello_length() <= 0)
            return 1;
        return UIApplicationMain(argc, argv, nil, nil);
    }
}
