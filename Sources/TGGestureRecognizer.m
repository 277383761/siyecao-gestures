#import "TGGestureRecognizer.h"

static inline BOOL TGIsTouching(const MTTouch *t) {
    // 3=MakeTouch, 4=Touching, 5=BreakTouch（快速轻点时可能只有 3/5 帧）
    return t->stage == 3 || t->stage == 4 || t->stage == 5;
}

#define TG_MAX_FINGERS 10

// 轻点去抖：
//  - 单个触摸帧的会话基本都是手掌/手指擦碰造成的杂讯，直接不算轻点
//  - 同一条轻点规则在极短时间内再次触发，视为同一次物理轻点被拆成了两段，忽略第二次
static const int TGMinTapFrames = 2;
static const double TGTapCooldown = 0.35;

typedef struct {
    int identifier;
    BOOL used;
    float x0, y0;
    float minX, maxX, minY, maxY;
} TGFingerTrack;

@implementation TGGestureRecognizer {
    BOOL _active;
    double _startTs;
    double _peakTs;
    double _startX, _startY;      // 会话第一帧质心
    double _peakStartX, _peakStartY; // 手指数达到峰值时的质心（用于边缘起手判定）
    double _refX, _refY;          // 达到峰值手指数时的质心
    double _lastX, _lastY;        // 最近一帧质心
    double _tapX, _tapY;          // 最近一帧（峰值手指数）的质心，用于角落判定
    int _peakCount;
    int _frames;
    BOOL _consumed;
    TGFingerTrack _tracks[TG_MAX_FINGERS];
    int _trackCount;

    // 待定单击（存在双击规则时，需要等待双击窗口结束再决定）
    BOOL _pendingTap;
    int _pendingFingers;
    double _pendingTs;
    double _pendingX, _pendingY;
    double _pendingDur;
    double _pendingMv;
    double _pendingWindow;
    CGEventFlags _pendingModifiers;
    TGAppContext *_pendingApp;

    // 轻点去抖：记录上一次真正触发的轻点规则与会话结束时间
    TGRule *_lastTapRule;
    double _lastTapTs;
}

- (instancetype)initWithRules:(NSArray<TGRule *> *)rules invertY:(BOOL)invertY {
    if ((self = [super init])) {
        _rules = [rules copy] ?: @[];
        _invertY = invertY;
    }
    return self;
}

- (void)setRules:(NSArray<TGRule *> *)rules {
    @synchronized(self) {
        _rules = [rules copy] ?: @[];
        [self clearPendingTap];
        _lastTapRule = nil;
        _lastTapTs = 0;
    }
}

- (void)reset {
    @synchronized(self) {
        [self resetSession];
        [self clearPendingTap];
        _lastTapRule = nil;
        _lastTapTs = 0;
    }
}

- (void)resetSession {
    _active = NO;
    _peakCount = 0;
    _frames = 0;
    _consumed = NO;
    _trackCount = 0;
}

- (void)clearPendingTap {
    _pendingTap = NO;
    _pendingFingers = 0;
    _pendingTs = 0;
    _pendingDur = 0;
    _pendingMv = 0;
    _pendingWindow = 0;
    _pendingModifiers = 0;
    _pendingApp = nil;
}

- (void)log:(NSString *)fmt, ... {
    if (!_logDetections || !self.onLog) return;
    va_list ap; va_start(ap, fmt);
    NSString *s = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    self.onLog(s);
}

- (CGEventFlags)currentModifiers {
    if (self.modifierProvider) return self.modifierProvider() & TGModifierMask;
    return CGEventSourceFlagsState(kCGEventSourceStateCombinedSessionState) & TGModifierMask;
}

- (TGAppContext *)contextSnapshot {
    return self.appContext;   // atomic 属性，返回强引用
}

#pragma mark - 轨迹

- (TGFingerTrack *)trackFor:(int)identifier create:(BOOL)create x:(float)x y:(float)y {
    for (int i = 0; i < _trackCount; i++)
        if (_tracks[i].used && _tracks[i].identifier == identifier) return &_tracks[i];
    if (!create || _trackCount >= TG_MAX_FINGERS) return NULL;
    TGFingerTrack *t = &_tracks[_trackCount++];
    t->used = YES;
    t->identifier = identifier;
    t->x0 = t->minX = t->maxX = x;
    t->y0 = t->minY = t->maxY = y;
    return t;
}

- (double)perFingerMovement {
    double mv = 0;
    for (int i = 0; i < _trackCount; i++) {
        if (!_tracks[i].used) continue;
        double m = MAX(_tracks[i].maxX - _tracks[i].minX, _tracks[i].maxY - _tracks[i].minY);
        if (m > mv) mv = m;
    }
    return mv;
}

#pragma mark - 区域判定

- (double)effectiveY:(double)y {
    return self.invertY ? (1.0 - y) : y;
}

- (BOOL)corner:(NSString *)corner containsX:(double)x y:(double)y size:(double)size {
    if (corner.length == 0) return YES;
    double ey = [self effectiveY:y];
    BOOL left = x <= size;
    BOOL right = x >= 1.0 - size;
    BOOL bottom = ey <= size;
    BOOL top = ey >= 1.0 - size;
    if ([corner isEqualToString:@"tl"]) return left && top;
    if ([corner isEqualToString:@"tr"]) return right && top;
    if ([corner isEqualToString:@"bl"]) return left && bottom;
    if ([corner isEqualToString:@"br"]) return right && bottom;
    return YES;
}

- (nullable NSString *)edgeAtX:(double)x y:(double)y size:(double)size {
    double ey = [self effectiveY:y];
    if (x <= size) return @"left";
    if (x >= 1.0 - size) return @"right";
    if (ey <= size) return @"bottom";
    if (ey >= 1.0 - size) return @"top";
    return nil;
}

- (BOOL)edge:(NSString *)edge containsX:(double)x y:(double)y size:(double)size {
    return [[self edgeAtX:x y:y size:size] isEqualToString:edge];
}

- (BOOL)direction:(NSString *)dir pointsInwardFromEdge:(NSString *)edge {
    if ([edge isEqualToString:@"left"]) return [dir isEqualToString:@"right"];
    if ([edge isEqualToString:@"right"]) return [dir isEqualToString:@"left"];
    if ([edge isEqualToString:@"bottom"]) return [dir isEqualToString:@"up"];
    if ([edge isEqualToString:@"top"]) return [dir isEqualToString:@"down"];
    return NO;
}

#pragma mark - 规则筛选

- (BOOL)rule:(TGRule *)r passesApp:(TGAppContext *)app modifiers:(CGEventFlags)flags {
    return [r appliesToApp:app] && [r acceptsModifiers:flags];
}

// 生效范围分层：指定应用(include) > 排除应用(exclude) > 所有应用(global)。
// 只在「最高的一层」里选规则——指定应用存在时，全局/排除规则完全不参与，
// 避免同一手势在指定应用里又触发全局动作。
static int TGScopeTier(TGRule *r) {
    if (r.scope == TGRuleScopeInclude) return 0;
    if (r.scope == TGRuleScopeExclude) return 1;
    return 2;
}

- (nullable TGRule *)bestTapRuleTaps:(int)taps
                             fingers:(int)f
                                 app:(TGAppContext *)app
                            modifiers:(CGEventFlags)flags
                                    x:(double)x
                                    y:(double)y
                             duration:(double)dur
                             movement:(double)mv {
    TGRule *best = nil;
    int bestScore = INT_MIN;
    int bestTier = INT_MAX;
    for (TGRule *r in _rules) {
        if (!r.enabled || r.type != TGRuleTypeTap || r.taps != taps) continue;
        if (r.fingers != f) continue;
        if (![self rule:r passesApp:app modifiers:flags]) continue;
        if (dur > r.maxDuration) continue;
        if (mv > r.maxMovement) continue;
        if (r.corner.length && ![self corner:r.corner containsX:x y:y size:r.cornerSize]) continue;
        int tier = TGScopeTier(r);
        if (tier < bestTier) { bestTier = tier; best = nil; bestScore = INT_MIN; }
        if (tier > bestTier) continue;
        int score = [r specificity];
        if (score > bestScore) { bestScore = score; best = r; }
    }
    return best;
}

- (nullable TGRule *)bestSwipeRuleAt:(double)ts
                                  cx:(double)cx
                                  cy:(double)cy
                                 app:(TGAppContext *)app
                           modifiers:(CGEventFlags)flags {
    double dur = ts - _startTs;
    double dx = cx - _refX;
    double dy = cy - _refY;
    if (self.invertY) dy = -dy;

    TGRule *best = nil;
    int bestScore = INT_MIN;
    int bestTier = INT_MAX;
    for (TGRule *r in _rules) {
        if (!r.enabled) continue;
        if (r.type != TGRuleTypeSwipe && r.type != TGRuleTypeEdgeSwipe) continue;
        if (r.fingers != _peakCount) continue;
        if (dur > r.maxDuration) continue;
        if (![self rule:r passesApp:app modifiers:flags]) continue;
        if (r.type == TGRuleTypeEdgeSwipe &&
            ![self edge:r.edge containsX:_peakStartX y:_peakStartY size:r.edgeSize]) {
            continue;
        }

        BOOL vertical = [r.direction isEqualToString:@"down"] || [r.direction isEqualToString:@"up"];
        double along = vertical ? dy : dx;
        double cross = vertical ? dx : dy;
        if (fabs(cross) > r.maxCross) continue;
        if (fabs(cross) > fabs(along) * r.maxCrossRatio) continue;

        BOOL hit = NO;
        if ([r.direction isEqualToString:@"down"])       hit = (along <= -r.minDistance);
        else if ([r.direction isEqualToString:@"up"])    hit = (along >= r.minDistance);
        else if ([r.direction isEqualToString:@"left"])  hit = (along <= -r.minDistance);
        else if ([r.direction isEqualToString:@"right"]) hit = (along >= r.minDistance);
        if (!hit) continue;

        int tier = TGScopeTier(r);
        if (tier < bestTier) { bestTier = tier; best = nil; bestScore = INT_MIN; }
        if (tier > bestTier) continue;
        int score = [r specificity];
        if (score > bestScore) { bestScore = score; best = r; }
    }
    return best;
}

- (nullable TGRule *)bestHoldRuleAt:(double)ts
                                 cx:(double)cx
                                 cy:(double)cy
                                  n:(int)n
                                app:(TGAppContext *)app
                          modifiers:(CGEventFlags)flags {
    double held = ts - _peakTs;
    double mv = [self perFingerMovement];
    TGRule *best = nil;
    int bestScore = INT_MIN;
    int bestTier = INT_MAX;
    for (TGRule *r in _rules) {
        if (!r.enabled || r.type != TGRuleTypeHold) continue;
        if (r.fingers != _peakCount || n != r.fingers) continue;
        if (held < r.holdDuration) continue;
        if (mv > r.maxMovement) continue;
        if (![self rule:r passesApp:app modifiers:flags]) continue;
        int tier = TGScopeTier(r);
        if (tier < bestTier) { bestTier = tier; best = nil; bestScore = INT_MIN; }
        if (tier > bestTier) continue;
        int score = [r specificity];
        if (score > bestScore) { bestScore = score; best = r; }
    }
    return best;
}

- (BOOL)pendingTapMatchesRule:(TGRule *)r {
    if (!_pendingTap || !r) return NO;
    if (_pendingFingers != r.fingers) return NO;
    if (![r appliesToApp:_pendingApp]) return NO;
    if (![r acceptsModifiers:_pendingModifiers]) return NO;
    if (_pendingDur > r.maxDuration || _pendingMv > r.maxMovement) return NO;
    if (r.corner.length &&
        ![self corner:r.corner containsX:_pendingX y:_pendingY size:r.cornerSize]) return NO;
    return YES;
}

- (BOOL)sameAppAs:(TGAppContext *)a other:(TGAppContext *)b {
    if (!a || !b) return YES;
    if (a.bundleID.length && b.bundleID.length) {
        return [a.bundleID caseInsensitiveCompare:b.bundleID] == NSOrderedSame;
    }
    return [[a displayName] caseInsensitiveCompare:[b displayName]] == NSOrderedSame;
}

#pragma mark - 触发

- (void)emitRule:(TGRule *)r detail:(NSString *)detail {
    if (!self.onTrigger) return;
    NSString *appName = [self contextSnapshot].displayName ?: @"未知应用";
    self.onTrigger(r, [NSString stringWithFormat:@"%@ · %@", appName, detail]);
}

// 同一条轻点规则短时间内重复命中：视为一次物理轻点被系统拆成了两段触摸会话。
// endedAt 传入「会话结束时间」而不是结算时间，避免双击窗口把冷却期算长。
- (BOOL)tapCooldownAllows:(TGRule *)r endedAt:(double)endedAt {
    if (r != _lastTapRule) return YES;
    return endedAt - _lastTapTs >= TGTapCooldown;
}

- (void)noteTapEmitted:(TGRule *)r endedAt:(double)endedAt {
    _lastTapRule = r;
    _lastTapTs = endedAt;
}

- (void)emitTapRule:(TGRule *)r fingers:(int)f detailSuffix:(NSString *)suffix endedAt:(double)endedAt {
    [self emitRule:r detail:[NSString stringWithFormat:@"%d 指%@", f, suffix]];
    [self noteTapEmitted:r endedAt:endedAt];
}

- (void)resolvePendingTapAt:(double)ts {
    if (!_pendingTap) return;
    int f = _pendingFingers;
    double x = _pendingX, y = _pendingY;
    double dur = _pendingDur, mv = _pendingMv;
    double endedAt = _pendingTs;
    CGEventFlags flags = _pendingModifiers;
    TGAppContext *app = _pendingApp;
    [self clearPendingTap];

    // 应用已经切换：不再把延迟的单击动作发到新应用里
    TGAppContext *current = [self contextSnapshot];
    if (![self sameAppAs:app other:current]) {
        [self log:@"待定单击因应用切换取消（原应用: %@）", app.displayName ?: @"?"];
        return;
    }

    TGRule *single = [self bestTapRuleTaps:1 fingers:f app:app modifiers:flags
                                          x:x y:y duration:dur movement:mv];
    if (single) {
        if (![self tapCooldownAllows:single endedAt:endedAt]) {
            [self log:@"轻点去抖：忽略重复触发 %@ (距今 %.0fms)", single.name, (ts - endedAt) * 1000];
            return;
        }
        [self log:@"轻点结算命中: %@", single.name];
        [self emitTapRule:single fingers:f detailSuffix:@"轻点" endedAt:endedAt];
    }
}

#pragma mark - 帧处理

- (void)processTouches:(const MTTouch *)touches count:(int)count timestamp:(double)ts {
    @synchronized(self) {
        int n = 0;
        double sx = 0, sy = 0;
        for (int i = 0; i < count; i++) {
            if (!TGIsTouching(&touches[i])) continue;
            sx += touches[i].normalizedVector.position.x;
            sy += touches[i].normalizedVector.position.y;
            n++;
        }

        if (n == 0) {
            if (_active) [self finishSession:ts];
            return;
        }

        double cx = sx / n, cy = sy / n;

        if (!_active) {
            _active = YES;
            _startTs = ts;
            _peakTs = ts;
            _peakCount = n;
            _frames = 1;
            _startX = _peakStartX = _refX = _lastX = _tapX = cx;
            _startY = _peakStartY = _refY = _lastY = _tapY = cy;
            _consumed = NO;
            _trackCount = 0;
            return;
        }

        _frames++;
        _lastX = cx; _lastY = cy;

        // 手指数达到新峰值：重置参考点与逐指轨迹
        if (n > _peakCount) {
            _peakCount = n;
            _peakTs = ts;
            _refX = cx; _refY = cy;
            _peakStartX = cx; _peakStartY = cy;
            _tapX = cx; _tapY = cy;
            _trackCount = 0;
        }

        // 仅在手指数等于峰值时采样逐指轨迹（此时全部手指都在）
        if (n == _peakCount) {
            _tapX = cx; _tapY = cy;
            for (int i = 0; i < count; i++) {
                if (!TGIsTouching(&touches[i])) continue;
                MTPoint p = touches[i].normalizedVector.position;
                TGFingerTrack *t = [self trackFor:touches[i].identifier create:YES x:p.x y:p.y];
                if (!t) continue;
                t->minX = MIN(t->minX, p.x); t->maxX = MAX(t->maxX, p.x);
                t->minY = MIN(t->minY, p.y); t->maxY = MAX(t->maxY, p.y);
            }
        }

        if (_consumed) return;
        if (self.recordingMode) return;

        TGAppContext *app = [self contextSnapshot];
        CGEventFlags flags = [self currentModifiers];

        // 长按：按住达到阈值时立即触发（不用等抬指）
        TGRule *hold = [self bestHoldRuleAt:ts cx:cx cy:cy n:n app:app modifiers:flags];
        if (hold) {
            _consumed = YES;
            [self log:@"长按命中: %@ (指=%d 时长=%.0fms)", hold.name, _peakCount, (ts - _peakTs) * 1000];
            [self emitRule:hold detail:[NSString stringWithFormat:@"%d 指长按", _peakCount]];
            return;
        }

        // 滑动：峰值手指数达到规则要求即可（滑动末尾手指数会减少）
        TGRule *swipe = [self bestSwipeRuleAt:ts cx:cx cy:cy app:app modifiers:flags];
        if (swipe) {
            _consumed = YES;
            double dx = cx - _refX, dy = cy - _refY;
            if (self.invertY) dy = -dy;
            [self log:@"滑动命中: %@ (指=%d 位移=%.3f/%.3f 时长=%.0fms)",
                  swipe.name, _peakCount, fabs(dx), fabs(dy), (ts - _startTs) * 1000];
            [self emitRule:swipe detail:[NSString stringWithFormat:@"%d 指%@", _peakCount, swipe.direction]];
        }
    }
}

- (void)finishSession:(double)ts {
    double dur = ts - _startTs;
    double mv = [self perFingerMovement];
    int f = _peakCount;
    double x = _tapX, y = _tapY;
    CGEventFlags flags = [self currentModifiers];
    TGAppContext *app = [self contextSnapshot];

    [self log:@"会话结束 peak=%d 帧=%d 时长=%.0fms 逐指位移=%.3f 应用=%@",
          f, _frames, dur * 1000, mv, app.displayName ?: @"?"];

    if (self.recordingMode) {
        [self emitRecordingWithDuration:dur movement:mv];
        [self resetSession];
        return;
    }

    if (!_consumed && f >= 2 && _frames < TGMinTapFrames) {
        [self log:@"触摸帧过少（%d 帧），按杂讯忽略，不触发轻点", _frames];
    }

    if (!_consumed && f >= 2 && _frames >= TGMinTapFrames) {
        TGRule *single = [self bestTapRuleTaps:1 fingers:f app:app modifiers:flags
                                              x:x y:y duration:dur movement:mv];
        TGRule *doubleRule = [self bestTapRuleTaps:2 fingers:f app:app modifiers:flags
                                                  x:x y:y duration:dur movement:mv];

        if (doubleRule && _pendingTap && [self sameAppAs:_pendingApp other:app] &&
            [self pendingTapMatchesRule:doubleRule] && ts - _pendingTs <= _pendingWindow) {
            // 完成双击
            double gap = ts - _pendingTs;
            [self clearPendingTap];
            _consumed = YES;
            if (![self tapCooldownAllows:doubleRule endedAt:ts]) {
                [self log:@"轻点去抖：忽略重复双击 %@ (间隔=%.0fms)", doubleRule.name, gap * 1000];
            } else {
                [self log:@"双击命中: %@ (指=%d 间隔=%.0fms)", doubleRule.name, f, gap * 1000];
                [self emitTapRule:doubleRule fingers:f detailSuffix:@"双击" endedAt:ts];
            }
        } else {
            if (_pendingTap) {
                // 上一次待定的轻点先结算（若已超出双击窗口）
                [self resolvePendingTapAt:ts];
            }
            if (doubleRule) {
                _pendingTap = YES;
                _pendingFingers = f;
                _pendingTs = ts;
                _pendingX = x;
                _pendingY = y;
                _pendingDur = dur;
                _pendingMv = mv;
                _pendingWindow = doubleRule.tapWindow;
                _pendingModifiers = flags;
                _pendingApp = app;
                [self log:@"轻点已记录，等待第二次轻点 (窗口=%.0fms，双击规则=%@)",
                      doubleRule.tapWindow * 1000, doubleRule.name];
            } else if (single) {
                _consumed = YES;
                if (![self tapCooldownAllows:single endedAt:ts]) {
                    [self log:@"轻点去抖：忽略重复触发 %@ (时长=%.0fms)", single.name, dur * 1000];
                } else {
                    [self log:@"轻点命中: %@ (指=%d 时长=%.0fms 位移=%.3f)", single.name, f, dur * 1000, mv];
                    [self emitTapRule:single fingers:f detailSuffix:@"轻点" endedAt:ts];
                }
            }
        }
    }

    if (_pendingTap && ts >= _pendingTs + _pendingWindow) {
        [self resolvePendingTapAt:ts];
    }

    [self resetSession];
}

- (void)emitRecordingWithDuration:(double)dur movement:(double)mv {
    int peak = _peakCount;
    double dx = _lastX - _refX;
    double dy = _lastY - _refY;
    if (self.invertY) dy = -dy;

    NSString *type = nil, *dir = @"", *edge = @"";
    if (dur <= 0.40 && mv <= 0.05) {
        type = @"tap";
    } else if (dur >= 0.50 && mv <= 0.05) {
        type = @"hold";
    } else if (MAX(fabs(dx), fabs(dy)) >= 0.05) {
        type = @"swipe";
        if (fabs(dy) >= fabs(dx)) dir = (dy < 0) ? @"down" : @"up";
        else dir = (dx < 0) ? @"left" : @"right";

        NSString *e = [self edgeAtX:_peakStartX y:_peakStartY size:0.10];
        if (e && [self direction:dir pointsInwardFromEdge:e]) {
            type = @"edgeSwipe";
            edge = e;
        }
    }

    if (type && self.onRecorded) {
        [self log:@"录制结果: %d 指 %@ %@ %@ (时长=%.0fms 位移=%.3f)",
              peak, type, dir, edge, dur * 1000, mv];
        self.onRecorded(peak, type, dir, edge, dur, mv);
    } else {
        [self log:@"录制未识别（动作过小或模糊）"];
        if (self.onRecorded) self.onRecorded(0, @"", @"", @"", dur, mv);
    }
}

- (void)tick:(double)ts {
    @synchronized(self) {
        if (!_pendingTap) return;
        if (ts < _pendingTs + _pendingWindow) return;
        // 可能正在完成第二次轻点：等这一轮触摸结束
        if (_active && _peakCount == _pendingFingers) return;
        [self resolvePendingTapAt:ts];
    }
}

@end