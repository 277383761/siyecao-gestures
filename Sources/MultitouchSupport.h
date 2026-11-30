// 私有框架 MultitouchSupport 的声明（社区通用定义，见 OpenMultitouchSupport / MiddleClick）
#ifndef MTS_H
#define MTS_H

#include <stdbool.h>
#include <CoreFoundation/CoreFoundation.h>

typedef struct { float x, y; } MTPoint;
typedef struct { MTPoint position, velocity; } MTVector;

// stage: 1=StartInRange 3=MakeTouch 4=Touching 5=BreakTouch 6=LingerInRange 7=OutOfRange
typedef struct {
    int frame;
    double timestamp;
    int identifier;
    int stage;
    int fingerID;
    int handID;
    MTVector normalizedVector;   // position.x/y ∈ [0,1]，y 向上增大（下滑时减小）
    float total;
    float pressure;
    float angle;
    float majorAxis;
    float minorAxis;
    MTVector absoluteVector;
    int unknown14;
    int unknown15;
    float density;
} MTTouch;

typedef struct MTDevice *MTDeviceRef;
typedef void (*MTFrameCallback)(MTDeviceRef device, MTTouch touches[], int numTouches, double timestamp, int frame);

bool MTDeviceIsAvailable(void);
MTDeviceRef MTDeviceCreateDefault(void);   // 必须用这个，CreateList 在 macOS 27 上不可用
MTDeviceRef* MTDeviceCreateList(void);
int MTDeviceStart(MTDeviceRef, int runMode);
int MTDeviceStop(MTDeviceRef);
bool MTDeviceIsRunning(MTDeviceRef);
void MTDeviceRelease(MTDeviceRef);
void MTRegisterContactFrameCallback(MTDeviceRef, MTFrameCallback);
void MTUnregisterContactFrameCallback(MTDeviceRef, MTFrameCallback);

#endif
