#import "TGGestureRecognizer.h"

static inline BOOL TGIsTouching(const MTTouch *t) {
    // 3=MakeTouch, 4=Touching, 5=BreakTouch（快速轻点时可能只有 3/5 帧）
    return t->stage == 3 || t->stage == 4 || t->stage == 5;
}

#define TG_MAX_FINGERS 10

typedef struct {
    int identifier;
    BOOL used;
    float x0, y0;
    float minX, maxX, minY, maxY;
} TGFingerTrack;

@implementation TGGestureRecognizer {
    BOOL _active;
    double _startTs;
    double _refX, _refY;          // 达到峰值手指数时的质心
    double _lastX, _lastY;        // 最近一帧质心
    int _peakCount;
    int _frames;
    BOOL _consumed;
    TGFingerTrack _tracks[TG_MAX_FINGERS];
    int _trackCount;
}

- (instancetype)initWithRules:(NSArray<TGRule *> *)rules invertY:(BOOL)invertY {
    if ((self = [super init])) {
        _rules = [rules copy] ?: @[];
        _invertY = invertY;
    }
    return self;
}

- (void)reset {
    _active = NO;
    _peakCount = 0;
    _frames = 0;
    _consumed = NO;
    _trackCount = 0;
}

- (void)log:(NSString *)fmt, ... {
    if (!_logDetections || !self.onLog) return;
    va_list ap; va_start(ap, fmt);
    NSString *s = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    self.onLog(s);
}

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

// 逐指最大位移（只在"手指数达到峰值"时采样，避免手指先后落下造成质心跳变）
- (double)perFingerMovement {
    double mv = 0;
    for (int i = 0; i < _trackCount; i++) {
        if (!_tracks[i].used) continue;
        double m = MAX(_tracks[i].maxX - _tracks[i].minX, _tracks[i].maxY - _tracks[i].minY);
        if (m > mv) mv = m;
    }
    return mv;
}

- (void)processTouches:(const MTTouch *)touches count:(int)count timestamp:(double)ts {
    int n = 0;
    double sx = 0, sy = 0;
    for (int i = 0; i < count; i++) {
        if (!TGIsTouching(&touches[i])) continue;
        sx += touches[i].normalizedVector.position.x;
        sy += touches[i].normalizedVector.position.y;
        n++;
    }

    if (n == 0) {
        if (_active) {
            double dur = ts - _startTs;
            double mv = [self perFingerMovement];
            [self log:@"会话结束 peak=%d 帧=%d 时长=%.0fms 逐指位移=%.3f", _peakCount, _frames, dur * 1000, mv];
            if (self.recordingMode) {
                if (!_consumed) {
                    double dx = _lastX - _refX;
                    double dy = _lastY - _refY;
                    if (self.invertY) dy = -dy;
                    NSString *type = nil, *dir = @"";
                    if (dur <= 0.40 && mv <= 0.05) {
                        type = @"tap";
                    } else if (MAX(fabs(dx), fabs(dy)) >= 0.05) {
                        type = @"swipe";
                        if (fabs(dy) >= fabs(dx)) dir = (dy < 0) ? @"down" : @"up";
                        else dir = (dx < 0) ? @"left" : @"right";
                    }
                    int peak = _peakCount;
                    _active = NO; _peakCount = 0; _frames = 0; _consumed = NO; _trackCount = 0;
                    if (type && self.onRecorded) {
                        [self log:@"录制结果: %d 指 %@ %@ (时长=%.0fms 位移=%.3f)", peak, type, dir, dur * 1000, mv];
                        self.onRecorded(peak, type, dir, dur, mv);
                    } else {
                        [self log:@"录制未识别（动作过小或模糊）"];
                        if (self.onRecorded) self.onRecorded(0, @"", @"", dur, mv);
                    }
                    return;
                }
            }
            if (!_consumed) {
                for (TGRule *r in self.rules) {
                    if (!r.enabled || r.type != TGRuleTypeTap) continue;
                    if (_peakCount != r.fingers) continue;
                    if (dur > r.maxDuration) continue;
                    if (mv > r.maxMovement) continue;
                    _consumed = YES;
                    [self log:@"轻点命中: %@ (指=%d 时长=%.0fms 位移=%.3f)", r.name, _peakCount, dur * 1000, mv];
                    if (self.onTrigger) self.onTrigger(r, [NSString stringWithFormat:@"%d 指轻点", _peakCount]);
                    break;
                }
            }
            _active = NO;
            _peakCount = 0;
            _frames = 0;
            _consumed = NO;
            _trackCount = 0;
        }
        return;
    }

    double cx = sx / n, cy = sy / n;

    if (!_active) {
        _active = YES;
        _startTs = ts;
        _peakCount = n;
        _frames = 1;
        _refX = cx; _refY = cy;
        _lastX = cx; _lastY = cy;
        _consumed = NO;
        _trackCount = 0;
        return;
    }

    _frames++;
    _lastX = cx; _lastY = cy;

    // 手指数达到新峰值：重置参考点与逐指轨迹
    if (n > _peakCount) {
        _peakCount = n;
        _refX = cx; _refY = cy;
        _trackCount = 0;
    }

    // 仅在手指数等于峰值时采样逐指轨迹（此时全部手指都在）
    if (n == _peakCount) {
        for (int i = 0; i < count; i++) {
            if (!TGIsTouching(&touches[i])) continue;
            MTPoint p = touches[i].normalizedVector.position;
            TGFingerTrack *t = [self trackFor:touches[i].identifier create:YES x:p.x y:p.y];
            if (!t) continue;
            t->minX = MIN(t->minX, p.x); t->maxX = MAX(t->maxX, p.x);
            t->minY = MIN(t->minY, p.y); t->maxY = MAX(t->maxY, p.y);
        }
    }

    // 滑动评估：峰值手指数达到规则要求即可（滑动末尾手指数会减少）
    if (_consumed || self.recordingMode) return;
    double dur = ts - _startTs;
    double dx = cx - _refX;
    double dy = cy - _refY;
    if (self.invertY) dy = -dy;

    for (TGRule *r in self.rules) {
        if (!r.enabled || r.type != TGRuleTypeSwipe) continue;
        if (_peakCount != r.fingers) continue;
        if (dur > r.maxDuration) continue;

        BOOL vertical = [r.direction isEqualToString:@"down"] || [r.direction isEqualToString:@"up"];
        double along = vertical ? dy : dx;
        double cross = vertical ? dx : dy;
        if (fabs(cross) > r.maxCross) continue;
        if (fabs(cross) > fabs(along) * r.maxCrossRatio) continue;

        BOOL hit = NO;
        if ([r.direction isEqualToString:@"down"])  hit = (along <= -r.minDistance);
        else if ([r.direction isEqualToString:@"up"]) hit = (along >= r.minDistance);
        else if ([r.direction isEqualToString:@"left"]) hit = (along <= -r.minDistance);
        else if ([r.direction isEqualToString:@"right"]) hit = (along >= r.minDistance);

        if (hit) {
            _consumed = YES;
            [self log:@"滑动命中: %@ (指=%d 位移=%.3f 时长=%.0fms)", r.name, _peakCount, fabs(along), dur * 1000];
            if (self.onTrigger) self.onTrigger(r, [NSString stringWithFormat:@"%d 指%@滑", _peakCount, r.direction]);
            return;
        }
    }
}

@end
