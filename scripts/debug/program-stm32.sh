#!/usr/bin/env bash
# Exit on error
set -e

# Error handling
trap 'printf "\n\nERROR at $0 line $LINENO. Exiting.\n\n"' ERR

elf_file=""
use_stm32_programmer="no"

# Help function
#--------------
# shellcheck disable=SC2317  # Don't warn about unreachable commands in this function
usage(){
   cat <<Endofmessage

    Program STM32 target

    Use: $0  [-h] [-f] [-s]

    optional arguments:

        -h display this help and exit

        -f elf file to program

        -s use STM32_Programmer_CLI instead of the default "st-flash" programmer

Endofmessage
}

get_version(){
    if [[ "${use_stm32_programmer}" = "no" ]]; then
        echo "st-flash version:"
        st-flash --version
    else
        echo "STM32_Programmer_CLI version:"
        STM32_Programmer_CLI --version
    fi
}

# parse input arguments
#----------------------
ParseArgs(){
    while [[ $# -gt 0 ]]; do
        arg="$1"
        case ${arg} in
            -f) elf_file=$2 ; shift 2;;
            -h) usage ; exit 0 ;    ;;
            -s) use_stm32_programmer="yes" ; shift ;;
            -v | --version) get_version ; exit 0 ;;
            -*) usage
                echo "unknown ${arg}"
                exit 1
                ;;
            *)  usage
                echo "unknown ${arg}"
                exit 1
                ;;
        esac
    done
}

# script starts here
#===================
main(){
    ParseArgs "$@"
    if [[ "${use_stm32_programmer}" = "no" ]]; then
        bin_file="${elf_file%.elf}.bin"
        # convert the elf to binary
        arm-none-eabi-objcopy -O binary "${elf_file}" "${bin_file}"
        st-flash erase
        st-flash --reset write "${bin_file}" 0x8000000
    else
        STM32_Programmer_CLI --version
        STM32_Programmer_CLI -c port=SWD -d "${elf_file}"
        STM32_Programmer_CLI -c port=SWD -rst
    fi
}

main "$@"
