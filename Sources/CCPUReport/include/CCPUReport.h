#pragma once
#include <CoreFoundation/CoreFoundation.h>

// Private libIOReport declarations adapted from Stats, Modules/CPU/bridge.h (MIT).
CFDictionaryRef IOReportCopyChannelsInGroup(CFStringRef, CFStringRef, uint64_t, uint64_t, uint64_t) CF_RETURNS_RETAINED;
CFTypeRef IOReportCreateSubscription(void *, CFMutableDictionaryRef, CFMutableDictionaryRef *, uint64_t, CFTypeRef) CF_RETURNS_RETAINED;
CFDictionaryRef IOReportCreateSamples(CFTypeRef, CFMutableDictionaryRef, CFTypeRef) CF_RETURNS_RETAINED;
CFDictionaryRef IOReportCreateSamplesDelta(CFDictionaryRef, CFDictionaryRef, CFTypeRef) CF_RETURNS_RETAINED;
CFStringRef IOReportChannelGetGroup(CFDictionaryRef) CF_RETURNS_NOT_RETAINED;
CFStringRef IOReportChannelGetSubGroup(CFDictionaryRef) CF_RETURNS_NOT_RETAINED;
CFStringRef IOReportChannelGetChannelName(CFDictionaryRef) CF_RETURNS_NOT_RETAINED;
int32_t IOReportChannelGetFormat(CFDictionaryRef);
CFStringRef IOReportChannelGetUnitLabel(CFDictionaryRef) CF_RETURNS_NOT_RETAINED;
int64_t IOReportSimpleGetIntegerValue(CFDictionaryRef, int32_t);
int32_t IOReportStateGetCount(CFDictionaryRef);
CFStringRef IOReportStateGetNameForIndex(CFDictionaryRef, int32_t) CF_RETURNS_NOT_RETAINED;
int64_t IOReportStateGetResidency(CFDictionaryRef, int32_t);
