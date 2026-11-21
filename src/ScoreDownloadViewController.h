#import <UIKit/UIKit.h>
#import "Models.h"

NS_ASSUME_NONNULL_BEGIN

@interface ScoreDownloadViewController : UIViewController

@property (nonatomic, copy, nullable) void (^onDownloadComplete)(IMSLPLibraryEntry *entry);

- (instancetype)initWithScoreFile:(IMSLPScoreFile *)scoreFile
                       workDetail:(IMSLPWorkDetail *)workDetail;

@end

NS_ASSUME_NONNULL_END
