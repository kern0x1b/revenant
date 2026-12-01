#import <Prebuilt/Prebuilt.h>
#import <UIKit/UIKit.h>

#include <stdint.h>

#include "lib/counter.h"

// The function of the Swift library.
int32_t hello_length(void);

int main(int argc, char *argv[])
{
    @autoreleasepool {
        if (hello_length() <= 0 || counter_next() != 1 || prebuilt_value() != 1)
            return 1;
        return UIApplicationMain(argc, argv, nil, nil);
    }
}
