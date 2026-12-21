// Tiny iOS 12 diagnostic app. No Swift runtime, no storyboard, no Rust: just UIKit.
// Shows whether a minimal app built and signed the same way as ProCraft Lite installs on iPad.
#import <UIKit/UIKit.h>

@interface AppDelegate : UIResponder <UIApplicationDelegate>
@property (strong, nonatomic) UIWindow *window;
@end

@implementation AppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    self.window = [[UIWindow alloc] initWithFrame:[[UIScreen mainScreen] bounds]];

    UIViewController *root = [[UIViewController alloc] init];
    root.view.backgroundColor = [UIColor colorWithRed:0.09 green:0.11 blue:0.15 alpha:1.0];

    UILabel *title = [[UILabel alloc] init];
    title.translatesAutoresizingMaskIntoConstraints = NO;
    title.text = @"Minitest OK";
    title.textColor = [UIColor whiteColor];
    title.font = [UIFont systemFontOfSize:44 weight:UIFontWeightBold];
    title.textAlignment = NSTextAlignmentCenter;

    UILabel *info = [[UILabel alloc] init];
    info.translatesAutoresizingMaskIntoConstraints = NO;
    info.textColor = [UIColor colorWithWhite:0.85 alpha:1.0];
    info.font = [UIFont systemFontOfSize:20];
    info.textAlignment = NSTextAlignmentCenter;
    info.numberOfLines = 0;
    UIDevice *dev = [UIDevice currentDevice];
    info.text = [NSString stringWithFormat:@"ProCraft Lite 诊断包 0.2.0\n%@ %@ (iOS %@)\n构建 %@",
                 dev.model, dev.name, dev.systemVersion, @"2026-12-21"];

    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    [button setTitle:@"点我一下" forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont systemFontOfSize:28 weight:UIFontWeightSemibold];
    button.backgroundColor = [UIColor colorWithRed:0.22 green:0.55 blue:1.0 alpha:1.0];
    [button setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    button.layer.cornerRadius = 12;
    button.contentEdgeInsets = UIEdgeInsetsMake(16, 36, 16, 36);
    [button addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];

    [root.view addSubview:title];
    [root.view addSubview:info];
    [root.view addSubview:button];
    [NSLayoutConstraint activateConstraints:@[
        [title.centerXAnchor constraintEqualToAnchor:root.view.centerXAnchor],
        [title.centerYAnchor constraintEqualToAnchor:root.view.centerYAnchor constant:-110],
        [info.centerXAnchor constraintEqualToAnchor:root.view.centerXAnchor],
        [info.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:18],
        [info.leadingAnchor constraintGreaterThanOrEqualToAnchor:root.view.leadingAnchor constant:24],
        [button.centerXAnchor constraintEqualToAnchor:root.view.centerXAnchor],
        [button.topAnchor constraintEqualToAnchor:info.bottomAnchor constant:36],
    ]];

    self.window.rootViewController = root;
    [self.window makeKeyAndVisible];
    return YES;
}

- (void)tapped:(UIButton *)sender {
    static NSInteger count = 0;
    count++;
    [sender setTitle:[NSString stringWithFormat:@"点到了 %ld", (long)count] forState:UIControlStateNormal];
}

@end

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([AppDelegate class]));
    }
}
