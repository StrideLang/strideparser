#ifndef STRIDE_TOKEN_ARENA_H
#define STRIDE_TOKEN_ARENA_H

#include <vector>
#include <memory>
#include <cstring>
#include <algorithm>

namespace strd {

class TokenArena {
public:
    static constexpr size_t DEFAULT_BLOCK_SIZE = 128 * 1024; // 128 KB chunk

    TokenArena(size_t blockSize = DEFAULT_BLOCK_SIZE)
        : m_blockSize(blockSize), m_currentOffset(blockSize) {}

    char* dup(const char* s, size_t len) {
        if (m_currentOffset + len + 1 > m_blockSize) {
            size_t allocSize = std::max(m_blockSize, len + 1);
            m_blocks.push_back(std::make_unique<char[]>(allocSize));
            m_currentOffset = 0;
        }
        char* dst = m_blocks.back().get() + m_currentOffset;
        std::memcpy(dst, s, len);
        dst[len] = '\0';
        m_currentOffset += len + 1;
        return dst;
    }

    void reset() {
        if (m_blocks.size() > 1) {
            auto first = std::move(m_blocks[0]);
            m_blocks.clear();
            m_blocks.push_back(std::move(first));
        }
        m_currentOffset = 0;
    }

    void clear() {
        m_blocks.clear();
        m_currentOffset = m_blockSize;
    }

private:
    size_t m_blockSize;
    size_t m_currentOffset;
    std::vector<std::unique_ptr<char[]>> m_blocks;
};

inline TokenArena& getTokenArena() {
    thread_local TokenArena arena;
    return arena;
}

} // namespace strd

#endif // STRIDE_TOKEN_ARENA_H
