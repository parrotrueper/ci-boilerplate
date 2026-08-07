FROM parrotrueper/arm32_fw_debug:1.2.0

# PC-Lint license file is not included in the image, you need to copy it from
# your local machine if you want to use PC-Lint.
#COPY ./pclp-subscription.lic /opt/pclp/
COPY --from=ghcr.io/astral-sh/uv:0.11.21 /uv /uvx /bin/

USER root
RUN echo 'export PATH="${PATH}:/workspace/scripts"' >> /etc/bash.bashrc
RUN echo 'export HISTFILE=/workspace/.bash_history' >> /etc/bash.bashrc
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
    ripgrep \
    rsync \
    sysstat \
    # .net & avalonia dependencies
    dbus-x11 \
    libgcc1 \
    liblttng-ust1 \
    libssl3 \
    liblttng-ust1 \
    x11-apps \
    # powershell dependency
    libicu76 \
    # .Net SDK
    && wget https://packages.microsoft.com/config/debian/13/packages-microsoft-prod.deb -O packages-microsoft-prod.deb \
    && dpkg -i packages-microsoft-prod.deb \
    && rm packages-microsoft-prod.deb \
    && DEBIAN_FRONTEND=noninteractive \
    apt-get update \
    && DEBIAN_FRONTEND=noninteractive \
    apt-get install -y --no-install-recommends \
    dotnet-sdk-10.0 \
    aspnetcore-runtime-10.0 \
    # powershell
    && wget https://github.com/PowerShell/PowerShell/releases/download/v7.6.3/powershell-lts_7.6.3-1.deb_amd64.deb \
    && dpkg -i powershell-lts_7.6.3-1.deb_amd64.deb \
    && apt-get install -f -y \
    && rm -rf /var/lib/apt/lists/* \
    && rm powershell-lts_7.6.3-1.deb_amd64.deb \
    # Avalonia
    && dotnet new install Avalonia.Templates \
    # clear out the cache
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* /var/tmp/*


USER rabbit
ENV NO_AT_BRIDGE=1
ENV GDK_DPI_SCALE=1.5
ENV CLICOLOR=1
ENV CLICOLOR_FORCE=1


