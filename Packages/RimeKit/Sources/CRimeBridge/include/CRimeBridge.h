//
//  CRimeBridge.h
//  RimeKit / CRimeBridge
//
//  librime 1.16.1 C API 的薄 Objective-C++ 封装。
//  所有方法都不是线程安全的：调用方必须保证对同一个 CRimeEngine 实例的调用串行执行
//  （Swift 层由 RimeEngine 内部的串行队列保证）。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// librime 初始化参数（对应 `RimeTraits`）。
@interface CRimeTraits : NSObject

@property (nonatomic, copy) NSString *sharedDataDir;
@property (nonatomic, copy) NSString *userDataDir;
@property (nonatomic, copy) NSString *logDir;
@property (nonatomic, copy, nullable) NSString *prebuiltDataDir;
@property (nonatomic, copy, nullable) NSString *stagingDir;
@property (nonatomic, copy) NSString *distributionName;
@property (nonatomic, copy) NSString *distributionCodeName;
@property (nonatomic, copy) NSString *distributionVersion;
@property (nonatomic, copy) NSString *appName;
/// 0 = INFO, 1 = WARNING, 2 = ERROR, 3 = FATAL
@property (nonatomic, assign) int minLogLevel;

- (instancetype)initWithSharedDataDir:(NSString *)sharedDataDir
                          userDataDir:(NSString *)userDataDir
                               logDir:(NSString *)logDir
    NS_DESIGNATED_INITIALIZER NS_SWIFT_NAME(init(sharedDataDir:userDataDir:logDir:));

- (instancetype)init NS_UNAVAILABLE;

@end

/// 一次按键/选词操作后的完整快照（RimeContext + 可选上屏文本）。
@interface CRimeSnapshot : NSObject

/// 当前编码（composition.preedit），无编码时为空串。
@property (nonatomic, copy) NSString *preedit;
/// 当前选中候选的上屏预览（commit_text_preview），无则空串。
@property (nonatomic, copy) NSString *commitPreview;
/// 本次操作产生的上屏文本；没有则为 nil。
@property (nonatomic, copy, nullable) NSString *commitText;
/// 当前页候选文本，顺序与 Rime 一致。
@property (nonatomic, copy) NSArray<NSString *> *candidates;
/// 当前页高亮候选下标（-1 表示无）。
@property (nonatomic, assign) NSInteger highlightedIndex;
@property (nonatomic, assign) NSInteger pageSize;
@property (nonatomic, assign) NSInteger pageNo;
@property (nonatomic, assign) BOOL isLastPage;
/// process_key 的返回值（按键是否被引擎处理）。
@property (nonatomic, assign) BOOL keyHandled;

@end

/// librime 会话句柄。
@interface CRimeSession : NSObject

@property (nonatomic, readonly) uintptr_t sessionId;

- (instancetype)init NS_UNAVAILABLE;

@end

/// librime 引擎封装。生命周期：initializeEngine → deployWithFullCheck: → createSession… → finalizeEngine。
@interface CRimeEngine : NSObject

/// librime 版本字符串（例如 "1.16.1"）。
+ (NSString *)librimeVersion NS_SWIFT_NAME(librimeVersion());

- (instancetype)initWithTraits:(CRimeTraits *)traits NS_DESIGNATED_INITIALIZER
    NS_SWIFT_NAME(init(traits:));

- (instancetype)init NS_UNAVAILABLE;

/// 调用 RimeSetup + RimeInitialize。重复调用安全；失败返回 NO。
- (BOOL)initializeEngine NS_SWIFT_NAME(initializeEngine());
/// 调用 RimeFinalize；未初始化时无操作。
- (void)finalizeEngine NS_SWIFT_NAME(finalizeEngine());
/// 运行维护线程并等待部署完成（start_maintenance + join_maintenance_thread）。
- (BOOL)deployWithFullCheck:(BOOL)fullCheck NS_SWIFT_NAME(deploy(fullCheck:));
- (BOOL)isMaintenanceMode NS_SWIFT_NAME(isMaintenanceMode());

- (nullable CRimeSession *)createSession NS_SWIFT_NAME(createSession());
- (void)destroySession:(CRimeSession *)session NS_SWIFT_NAME(destroySession(_:));

- (BOOL)selectSchema:(NSString *)schemaId session:(CRimeSession *)session
    NS_SWIFT_NAME(selectSchema(_:session:));
- (nullable NSString *)currentSchemaIdForSession:(CRimeSession *)session
    NS_SWIFT_NAME(currentSchemaId(session:));

/// 处理一次按键并取回 commit + context。keycode 为 X11 keysym（ASCII 字符即其码值）。
- (nullable CRimeSnapshot *)processKey:(int)keycode
                                  mask:(int)mask
                               session:(CRimeSession *)session
    NS_SWIFT_NAME(processKey(_:mask:session:));

/// 选择当前页第 index 个候选。选中失败返回 nil；成功返回选中后的快照（commitText 可能为 nil）。
- (nullable CRimeSnapshot *)selectCandidateOnCurrentPage:(NSInteger)index
                                                 session:(CRimeSession *)session
    NS_SWIFT_NAME(selectCandidate(onCurrentPage:session:));

/// 清空当前编码。
- (nullable CRimeSnapshot *)clearCompositionForSession:(CRimeSession *)session
    NS_SWIFT_NAME(clearComposition(session:));

/// 设置运行时选项（如 ascii_mode / full_shape / ascii_punct）。
- (BOOL)setOption:(NSString *)option
            value:(BOOL)value
          session:(CRimeSession *)session
    NS_SWIFT_NAME(setOption(_:value:session:));

/// 同步用户数据（用户词库落盘）。
- (BOOL)syncUserData NS_SWIFT_NAME(syncUserData());

@end

NS_ASSUME_NONNULL_END
