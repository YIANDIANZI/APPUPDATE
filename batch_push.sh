#!/bin/bash

# 带自动重试的推送函数（失败后等5秒重试，最多3次）
push_with_retry() {
    local max_retries=3
    local count=1
    while [ $count -le $max_retries ]; do
        echo "Pushing to origin main (attempt $count/$max_retries)..."
        if git push origin main; then
            echo "Push succeeded! Waiting 3 seconds before next batch..."
            sleep 3
            return 0
        fi
        echo "Push failed. Waiting 5 seconds before retry..."
        sleep 5
        count=$((count + 1))
    done
    echo "ERROR: Push failed after $max_retries attempts."
    return 1
}

# 1. 启动时先检查是否还有之前已 commit 但未 push 的记录，有则先推送
if [ -n "$(git log origin/main..HEAD --oneline 2>/dev/null)" ]; then
    echo "Found unpushed commits, pushing them first..."
    push_with_retry || exit 1
fi

# 2. 循环获取未暂存/未追踪的文件列表（排除 app/rubish/ 和脚本自身），每次最多取 5 个
while true; do
    mapfile -t files < <(git status --porcelain -uall | awk '{print substr($0, 4)}' | grep -v '^app/rubish/' | grep -v '^batch_push\.sh$' | head -n 5)

    # 如果没有剩余文件，退出循环
    if [ ${#files[@]} -eq 0 ]; then
        break
    fi

    echo "=========================================="
    echo "Staging batch of ${#files[@]} files:"
    for f in "${files[@]}"; do
        echo "  - $f"
        git add "$f"
    done

    if ! git diff --cached --quiet; then
        git commit -m "Batch update (${#files[@]} files)"
        push_with_retry || exit 1
    fi
done

echo "=========================================="
echo "All files have been committed and pushed!"
