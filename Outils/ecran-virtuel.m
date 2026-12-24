// Ajoute un second écran simulé à droite du premier, tant que ce programme tourne.
// Fonctions privées de macOS, réservées aux tests sur une machine jetable.
#import <AppKit/AppKit.h>

@interface CGVirtualDisplayDescriptor : NSObject
@property(strong) dispatch_queue_t queue;
@property(strong) NSString *name;
@property unsigned int maxPixelsWide, maxPixelsHigh, productID, vendorID, serialNum;
@property CGSize sizeInMillimeters;
@end
@interface CGVirtualDisplayMode : NSObject
- (instancetype)initWithWidth:(unsigned int)w height:(unsigned int)h refreshRate:(double)r;
@end
@interface CGVirtualDisplaySettings : NSObject
@property unsigned int hiDPI;
@property(strong) NSArray *modes;
@end
@interface CGVirtualDisplay : NSObject
- (instancetype)initWithDescriptor:(CGVirtualDisplayDescriptor *)d;
- (BOOL)applySettings:(CGVirtualDisplaySettings *)s;
@property(readonly) unsigned int displayID;
@end

int main(void) {
  @autoreleasepool {
    CGVirtualDisplayDescriptor *d = [NSClassFromString(@"CGVirtualDisplayDescriptor") new];
    if (!d) { fprintf(stderr, "écran simulé indisponible\n"); return 1; }
    d.queue = dispatch_get_main_queue();
    d.name = @"Écran d'essai";
    d.maxPixelsWide = 1280; d.maxPixelsHigh = 800;
    d.sizeInMillimeters = CGSizeMake(340, 210);
    d.productID = 0x1234; d.vendorID = 0x3456; d.serialNum = 1;
    CGVirtualDisplay *e = [[NSClassFromString(@"CGVirtualDisplay") alloc] initWithDescriptor:d];
    CGVirtualDisplaySettings *s = [NSClassFromString(@"CGVirtualDisplaySettings") new];
    s.hiDPI = 0;
    s.modes = @[[[NSClassFromString(@"CGVirtualDisplayMode") alloc] initWithWidth:1280 height:800 refreshRate:60]];
    if (!e || ![e applySettings:s]) { fprintf(stderr, "écran simulé refusé\n"); return 1; }
    [NSThread sleepForTimeInterval:2];
    CGDisplayConfigRef c;
    if (CGBeginDisplayConfiguration(&c) == kCGErrorSuccess) {
      CGConfigureDisplayOrigin(c, e.displayID, (int32_t)CGDisplayBounds(CGMainDisplayID()).size.width, 0);
      CGCompleteDisplayConfiguration(c, kCGConfigureForSession);
    }
    printf("écran simulé %u\n", e.displayID); fflush(stdout);
    dispatch_main();
  }
}
