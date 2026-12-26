# Linux/amd64. Pull only public build inputs; never copy a firmware checkout here.
FROM ubuntu:24.04@sha256:541f4bc68ba6724c7bbf055e3f8e9fd1be134f690a5521a22e7904249ed82f09 AS base
ENV LANG=C.UTF-8
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    ca-certificates cmake git ninja-build openjdk-21-jre xvfb xauth fonts-dejavu-core \
    libgbm1 libgtk-3-0t64 libnss3 libasound2t64 \
    && rm -rf /var/lib/apt/lists/*

FROM base AS fetch
RUN apt-get update && apt-get install -y --no-install-recommends curl unzip xz-utils \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /tmp/dist

FROM fetch AS mx-download
RUN curl -fsSL --retry 3 --header 'If-Match: "f7aae33a19027af7b682b52406d30b97"' \
    https://sw-center.st.com/packs/resource/library/stm32cube_mx_v6181-lin.zip -o cube.zip

FROM fetch AS mx
COPY --from=mx-download /tmp/dist/cube.zip .
RUN unzip -q cube.zip 'MX/*' -d /opt && mv /opt/MX /opt/cubemx \
    && grep -q 'DB.6.0.181' /opt/cubemx/db/package.xml \
    && test -s /opt/cubemx/help/software_license_agreement.pdf

FROM fetch AS arm-download
RUN curl -fsSL --retry 3 https://developer.arm.com/-/media/Files/downloads/gnu/14.3.rel1/binrel/arm-gnu-toolchain-14.3.rel1-x86_64-arm-none-eabi.tar.xz -o arm.tar.xz

FROM fetch AS arm
COPY --from=arm-download /tmp/dist/arm.tar.xz .
RUN echo '8f6903f8ceb084d9227b9ef991490413014d991874a1e34074443c2a72b14dbd  arm.tar.xz' | sha256sum -c - \
    && mkdir /opt/arm && tar -xJf arm.tar.xz -C /opt/arm --strip-components=1

FROM fetch AS tools-download
RUN curl -fsSL --retry 3 https://github.com/HITSZ-WTRobot/stm32tool/releases/download/v0.7.1/stm32tool-linux-v0.7.1 -o stm32tool \
    && curl -fsSL --retry 3 https://raw.githubusercontent.com/HITSZ-WTRobot/stm32tool/25fda57a5720ae09c78c361ee6b8977dc08de12f/LICENSE -o stm32tool.LICENSE \
    && curl -fsSL --retry 3 https://github.com/HITSZ-WTRobot-Packages/cpkg/releases/download/v0.6.0-fix1/cpkg-v0.6.0-fix1-x86_64-unknown-linux-gnu.tar.gz -o cpkg.tar.gz \
    && curl -fsSL --retry 3 https://raw.githubusercontent.com/HITSZ-WTRobot-Packages/index/1324ddb5f3c315a357491d7ee016a60238e06fc0/cpkg_index.json -o cpkg_index.json

FROM fetch AS tools
COPY --from=tools-download /tmp/dist/ ./
RUN echo '8c3f34c0dc59e41bafb48cb9b55daccb3f46c8f71fb4e1d32684bb64c0bddeb4  stm32tool' | sha256sum -c - \
    && echo '45349ceb49e8e6500e526c7ab5355f605a01f2fd7585f43894cad7fdde30f153  stm32tool.LICENSE' | sha256sum -c - \
    && echo '97cc5ac3145d35c44a64cc8c2dabe94ecba136dacdc75d3a7d022654f7a3352b  cpkg.tar.gz' | sha256sum -c - \
    && echo 'd3c6bff904513ceae29be90f8a8bcac9440a6259ffdfc121fa03497ba780641a  cpkg_index.json' | sha256sum -c - \
    && tar -xzf cpkg.tar.gz --strip-components=1 \
    && install -D stm32tool /out/bin/stm32tool && install cpkg /out/bin/cpkg \
    && install -Dm644 LICENSE /out/share/licenses/cpkg/LICENSE \
    && install -Dm644 stm32tool.LICENSE /out/share/licenses/stm32tool/LICENSE

FROM fetch AS h7
# CubeMX discovers this exact version by its package.xml and repository path.
RUN git clone --depth 1 --sparse --filter=blob:none --branch v1.13.1 https://github.com/STMicroelectronics/STM32CubeH7.git /h7 \
    && cd /h7 && test "$(git rev-parse HEAD)" = 4a358b8aad71369e1af744ad54e28235c578882f \
    && git sparse-checkout set Drivers/CMSIS/Include Drivers/CMSIS/Core/Include Drivers/CMSIS/RTOS2/Include Drivers/CMSIS/Device/ST Middlewares/Third_Party \
    && git submodule update --init --depth 1 --jobs 4 -- Drivers/CMSIS/Device/ST/STM32H7xx \
        Drivers/STM32H7xx_HAL_Driver Middlewares/Third_Party/FreeRTOS Middlewares/Third_Party/LwIP \
    && find . -name .git -prune -exec rm -rf '{}' +

FROM base
LABEL org.opencontainers.image.source="https://github.com/Wleaf666/stm32-ci" \
      org.opencontainers.image.description="Linux amd64: STM32CubeMX 6.18.1, STM32CubeH7 1.13.1, Arm GNU 14.3, stm32tool 0.7.1, cpkg 0.6.0-fix1"
ENV PATH="/opt/arm/bin:${PATH}" HOME=/home/ubuntu
COPY --from=mx /opt/cubemx /opt/cubemx
COPY --from=arm /opt/arm /opt/arm
COPY --from=tools /out/ /usr/local/
COPY --from=tools --chown=ubuntu:ubuntu /tmp/dist/cpkg_index.json /home/ubuntu/.cpkg/cpkg_index.json
COPY --from=h7 /h7/ /home/ubuntu/STM32Cube/Repository/STM32Cube_FW_H7_V1.13.1/
COPY --chmod=755 bin/stm32cubemx bin/build-firmware /usr/local/bin/
RUN install -d -o ubuntu -g ubuntu /workspace
USER ubuntu
WORKDIR /workspace
CMD ["build-firmware"]
