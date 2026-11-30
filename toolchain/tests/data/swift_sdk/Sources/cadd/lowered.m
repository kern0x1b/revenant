#import <Foundation/Foundation.h>

// The SDK declares this for iOS 8; only the lowered header of the overlay lets a program for iOS 6 name it.
#pragma clang diagnostic error "-Wunguarded-availability"

int cadd_lowered(void) { return (int)NSQualityOfServiceUtility; }
