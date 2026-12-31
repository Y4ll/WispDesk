// WispDesk: the trimmed WebKit has no Web Audio, so BaseAudioContext.cpp (where patch 0049 defines this) is not
// built, while patch 0052's memory report still asks for the count.
#include <cstddef>

namespace WebCore {
__attribute__((weak)) size_t wispLiveAudioContextCount() { return 0; }
}
