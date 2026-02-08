cmake_minimum_required(VERSION 3.5)
project(ORB_SLAM3)

IF(NOT CMAKE_BUILD_TYPE)
  SET(CMAKE_BUILD_TYPE Release)
ENDIF()

message(STATUS "Build type: ${CMAKE_BUILD_TYPE}")
add_definitions(-DBUILD_TYPE="${CMAKE_BUILD_TYPE}")

option(ASSERT_DISABLE "Disable Asserts via NDEBUG define" ON)
if(ASSERT_DISABLE)
    set(CMAKE_CXX_FLAGS "${CMAKE_CXX_FLAGS} -DNDEBUG")
    set(CMAKE_C_FLAGS "${CMAKE_C_FLAGS} -DNDEBUG")
    message(STATUS "Asserts: Disabled")
else()
    message(STATUS "Asserts: Enabled!!!")
endif()

# Check if tar is installed
execute_process(
    COMMAND tar --version
    RESULT_VARIABLE tar_installed
    OUTPUT_QUIET
    ERROR_QUIET
)
if(NOT tar_installed EQUAL 0)
    message(STATUS "tar is not installed. Installing tar...")

    # Check if the user is root
    execute_process(
        COMMAND id -u
        OUTPUT_VARIABLE USER_ID
        OUTPUT_STRIP_TRAILING_WHITESPACE
    )

    if(USER_ID EQUAL 0)
        execute_process(
            COMMAND apt-get update
            COMMAND apt-get install -y tar
            RESULT_VARIABLE install_result
        )
    else()
        execute_process(
            COMMAND sudo apt-get update
            COMMAND sudo apt-get install -y tar
            RESULT_VARIABLE install_result
        )
    endif()

    if(NOT install_result EQUAL 0)
        message(FATAL_ERROR "Failed to install tar. Please install it manually.")
    endif()
endif()

# Check if the vocabulary file exists and extract it if it doesn't
if(NOT EXISTS "${PROJECT_SOURCE_DIR}/Vocabulary/ORBvoc.txt")
    message(STATUS "Uncompressing vocabulary ...")
    execute_process(
        COMMAND ${CMAKE_COMMAND} -E tar xzf ORBvoc.txt.tar.gz
        WORKING_DIRECTORY ${PROJECT_SOURCE_DIR}/Vocabulary
    )
    execute_process(
        COMMAND ${CMAKE_COMMAND} -E ls -l
        WORKING_DIRECTORY ${PROJECT_SOURCE_DIR}/Vocabulary
    )
endif()

# Add an option to download the dataset
option(DOWNLOAD_DATASET "Download the EuRoc dataset" OFF)

set(DATASET_DIR "${PROJECT_SOURCE_DIR}/Datasets/EuRoc")

if(EXISTS ${DATASET_DIR})
    message(STATUS "The dataset directory already exists: ${DATASET_DIR}")
else()
    set(DOWNLOAD_DATASET ON)
endif()

# ---- EuRoC dataset helper (custom target + hint) ----
# Creates a build target:
#   cmake --build "<build_dir>" --target download_euroc
#
# The script downloads 3 new payloads, extracts them, and creates legacy entries:
#   ${DATASET_DIR}/MH_01_easy, ${DATASET_DIR}/V1_01_easy, ...

option(EUROC_KEEP_ZIPS "Keep downloaded EuRoC zip payloads after extraction" OFF)
option(EUROC_CREATE_LEGACY_LAYOUT "Create legacy EuRoC layout entries at DATASET_DIR root" ON)
option(EUROC_LINK_FALLBACK_COPY "If linking fails, copy folders (slow, uses space)" OFF)

# If your project already defines DATASET_DIR elsewhere, this won't override it.
if(NOT DEFINED DATASET_DIR OR "${DATASET_DIR}" STREQUAL "")
    set(DATASET_DIR "${CMAKE_SOURCE_DIR}/data/euroc" CACHE PATH "EuRoC dataset directory")
endif()

set(EUROC_SCRIPT "${CMAKE_CURRENT_LIST_DIR}/scripts/get_euroc.sh")

find_program(BASH_EXEC bash)

# Convert ON/OFF -> 1/0 for the script
set(_EUROC_KEEP 0)
if(EUROC_KEEP_ZIPS)
    set(_EUROC_KEEP 1)
endif()

set(_EUROC_LEGACY 1)
if(NOT EUROC_CREATE_LEGACY_LAYOUT)
    set(_EUROC_LEGACY 0)
endif()

set(_EUROC_COPY 0)
if(EUROC_LINK_FALLBACK_COPY)
    set(_EUROC_COPY 1)
endif()

# Define the target (or a helpful failing target if prerequisites are missing)
if(BASH_EXEC AND EXISTS "${EUROC_SCRIPT}")
    add_custom_target(download_euroc
        COMMAND "${CMAKE_COMMAND}" -E env
            "EUROC_KEEP_ZIPS=${_EUROC_KEEP}"
            "EUROC_CREATE_LEGACY_LAYOUT=${_EUROC_LEGACY}"
            "EUROC_LINK_FALLBACK_COPY=${_EUROC_COPY}"
            "${BASH_EXEC}" "${EUROC_SCRIPT}" "${DATASET_DIR}"
        USES_TERMINAL
        COMMENT "Downloading EuRoC dataset into: ${DATASET_DIR}"
        VERBATIM
    )
else()
    add_custom_target(download_euroc
        COMMAND "${CMAKE_COMMAND}" -E echo "ERROR: Cannot run download_euroc."
        COMMAND "${CMAKE_COMMAND}" -E echo " - bash found: ${BASH_EXEC}"
        COMMAND "${CMAKE_COMMAND}" -E echo " - script exists: ${EUROC_SCRIPT}"
        COMMAND "${CMAKE_COMMAND}" -E false
        USES_TERMINAL
        VERBATIM
    )
endif()

# ---- Configure-time check + instruction ----
# Check for legacy layout at dataset root (what your code expects).
set(_EUROC_EXPECTED
    MH_01_easy MH_02_easy MH_03_medium MH_04_difficult MH_05_difficult
    V1_01_easy V1_02_medium V1_03_difficult
    V2_01_easy V2_02_medium V2_03_difficult
)

set(_EUROC_MISSING "")
foreach(_seq IN LISTS _EUROC_EXPECTED)
    if(NOT EXISTS "${DATASET_DIR}/${_seq}")
        list(APPEND _EUROC_MISSING "${_seq}")
    endif()
endforeach()

if(_EUROC_MISSING)
    list(LENGTH _EUROC_MISSING _miss_n)
    message(STATUS "EuRoC dataset not detected in legacy layout at: ${DATASET_DIR}")
    message(STATUS "Missing ${_miss_n} expected entries (e.g. ${DATASET_DIR}/MH_01_easy).")
    message(STATUS "To download and set up the legacy layout, run:")
    message(STATUS "  cmake --build \"${CMAKE_BINARY_DIR}\" --target download_euroc")
else()
    message(STATUS "EuRoC dataset detected (legacy layout) at: ${DATASET_DIR}")
endif()

# Keep compatibility with existing workflows:
# If someone sets DOWNLOAD_DATASET=ON expecting action, print the same hint.
if(DOWNLOAD_DATASET)
    message(STATUS "NOTE: DOWNLOAD_DATASET is ON, but downloads are now done via the custom target.")
    message(STATUS "Run: cmake --build \"${CMAKE_BINARY_DIR}\" --target download_euroc")
endif()


# To clean up the build
# TODO: uncomment one at a time, and fix these!!!
set(CMAKE_CXX_FLAGS "${CMAKE_CXX_FLAGS} -Wno-conversion-null -Wno-deprecated -Wno-deprecated-declarations -Wno-sign-compare -Wno-unused-but-set-variable -Wno-unused-variable -Wno-reorder -Wno-unused-but-set-variable -Wno-dangling-else -Wno-uninitialized -Wno-maybe-uninitialized -Wno-aggressive-loop-optimizations -Wno-class-memaccess -Wno-unused-local-typedefs -Wno-overloaded-virtual -Wno-array-bounds -Wno-error=array-bounds")

# Set C++ flags based on the build type
if(CMAKE_BUILD_TYPE STREQUAL "Debug")
    set(CMAKE_CXX_FLAGS "${CMAKE_CXX_FLAGS} -Og -g")
    set(CMAKE_C_FLAGS "${CMAKE_C_FLAGS} -Og -g")
elseif(CMAKE_BUILD_TYPE STREQUAL "Release")
    set(CMAKE_C_FLAGS "${CMAKE_C_FLAGS}  -Wall   -O3")
    set(CMAKE_CXX_FLAGS "${CMAKE_CXX_FLAGS}  -Wall   -O3")
elseif(CMAKE_BUILD_TYPE STREQUAL "RelWithDebInfo")
    set(CMAKE_C_FLAGS "${CMAKE_C_FLAGS}  -Wall   -O2 -g")
    set(CMAKE_CXX_FLAGS "${CMAKE_CXX_FLAGS} -O2 -g")
elseif(CMAKE_BUILD_TYPE STREQUAL "MinSizeRel")
    set(CMAKE_C_FLAGS "${CMAKE_C_FLAGS}  -Wall   -Os")
    set(CMAKE_CXX_FLAGS "${CMAKE_CXX_FLAGS} -Os")
endif()

set(CMAKE_C_FLAGS "${CMAKE_C_FLAGS} -march=native")
set(CMAKE_CXX_FLAGS "${CMAKE_CXX_FLAGS} -march=native")

# Check C++11 or C++0x support
include(CheckCXXCompilerFlag)
CHECK_CXX_COMPILER_FLAG("-std=c++17" COMPILER_SUPPORTS_CXX17)
CHECK_CXX_COMPILER_FLAG("-std=c++14" COMPILER_SUPPORTS_CXX14)
CHECK_CXX_COMPILER_FLAG("-std=c++11" COMPILER_SUPPORTS_CXX11)

if(COMPILER_SUPPORTS_CXX17)
   set(CMAKE_CXX_FLAGS "${CMAKE_CXX_FLAGS} -std=c++17")
   message(STATUS "Using flags -std=c++17.")
elseif(COMPILER_SUPPORTS_CXX14)
   set(CMAKE_CXX_FLAGS "${CMAKE_CXX_FLAGS} -std=c++14")
   message(STATUS "Using flag -std=c++14.")
elseif(COMPILER_SUPPORTS_CXX11)
   set(CMAKE_CXX_FLAGS "${CMAKE_CXX_FLAGS} -std=c++11")
   message(STATUS "Using flag -std=c++11.")
else()
   message(FATAL_ERROR "The compiler ${CMAKE_CXX_COMPILER} has no C++17,14,11 support. Please use a different C++ compiler.")
endif()

LIST(APPEND CMAKE_MODULE_PATH ${PROJECT_SOURCE_DIR}/cmake_modules)

# Check for OS type and request user to install libopencv-dev if not installed
if(UNIX AND NOT APPLE)
    # Check for libopencv-dev or opencv-dev
    execute_process(
        COMMAND dpkg -s libopencv-dev
        RESULT_VARIABLE libopencv_installed
        OUTPUT_QUIET
        ERROR_QUIET
    )

    execute_process(
        COMMAND dpkg -s opencv-dev
        RESULT_VARIABLE opencv_dev_installed
        OUTPUT_QUIET
        ERROR_QUIET
    )
    # If neither is installed
    if(NOT libopencv_installed EQUAL 0 AND NOT opencv_dev_installed EQUAL 0)
        message(STATUS "libopencv-dev is not installed. Installing libopencv-dev...")
        
        # Check if the user is root
        execute_process(
            COMMAND id -u
            OUTPUT_VARIABLE USER_ID
            OUTPUT_STRIP_TRAILING_WHITESPACE
        )
        
        if(USER_ID EQUAL 0)
            execute_process(
                COMMAND apt-get update
                COMMAND apt-get install -y libopencv-dev
                RESULT_VARIABLE install_result
            )
        else()
            execute_process(
                COMMAND sudo apt-get update
                COMMAND sudo apt-get install -y libopencv-dev
                RESULT_VARIABLE install_result
            )
        endif()

        if(NOT install_result EQUAL 0)
            message(FATAL_ERROR "Failed to install libopencv-dev. Please install it manually.")
        endif()
    endif()
endif()

find_package(OpenCV 4.4)
if(NOT OpenCV_FOUND)
    message(FATAL_ERROR "OpenCV > 4.4 not found.")
endif()

# Check for OS type and request user to install libeigen3-dev if not installed
if(UNIX AND NOT APPLE)
    execute_process(
        COMMAND dpkg -s libeigen3-dev
        RESULT_VARIABLE eigen_installed
        OUTPUT_QUIET
        ERROR_QUIET
    )
    if(NOT eigen_installed EQUAL 0)
        message(STATUS "libeigen3-dev is not installed. Installing libeigen3-dev...")
        
        # Check if the user is root
        execute_process(
            COMMAND id -u
            OUTPUT_VARIABLE USER_ID
            OUTPUT_STRIP_TRAILING_WHITESPACE
        )
        
        if(USER_ID EQUAL 0)
            execute_process(
            COMMAND apt-get update
            COMMAND apt-get install -y libeigen3-dev
            RESULT_VARIABLE install_result
            )
        else()
            execute_process(
            COMMAND sudo apt-get update
            COMMAND sudo apt-get install -y libeigen3-dev
            RESULT_VARIABLE install_result
            )
        endif()

        if(NOT install_result EQUAL 0)
            message(FATAL_ERROR "Failed to install libeigen3-dev. Please install it manually.")
        endif()
    endif()
endif()

# Check for OS type and request user to install libgl-dev if not installed
if(UNIX AND NOT APPLE)
    execute_process(
        COMMAND dpkg -s libgl-dev
        RESULT_VARIABLE libgl_installed
        OUTPUT_QUIET
        ERROR_QUIET
    )
    if(NOT libgl_installed EQUAL 0)
        message(STATUS "libgl-dev is not installed. Installing libgl-dev...")
        
        # Check if the user is root
        execute_process(
            COMMAND id -u
            OUTPUT_VARIABLE USER_ID
            OUTPUT_STRIP_TRAILING_WHITESPACE
        )
        
        if(USER_ID EQUAL 0)
            execute_process(
                COMMAND apt-get update
                COMMAND apt-get install -y libgl-dev
                RESULT_VARIABLE install_result
            )
        else()
            execute_process(
                COMMAND sudo apt-get update
                COMMAND sudo apt-get install -y libgl-dev
                RESULT_VARIABLE install_result
            )
        endif()

        if(NOT install_result EQUAL 0)
            message(FATAL_ERROR "Failed to install libgl-dev. Please install it manually.")
        endif()
    endif()
endif()

# Check for OS type and request user to install libssl-dev if not installed
if(UNIX AND NOT APPLE)
    execute_process(
        COMMAND dpkg -s libssl-dev
        RESULT_VARIABLE libssl_installed
        OUTPUT_QUIET
        ERROR_QUIET
    )
    if(NOT libssl_installed EQUAL 0)
        message(STATUS "libssl-dev is not installed. Installing libssl-dev...")
        
        # Check if the user is root
        execute_process(
            COMMAND id -u
            OUTPUT_VARIABLE USER_ID
            OUTPUT_STRIP_TRAILING_WHITESPACE
        )
        
        if(USER_ID EQUAL 0)
            execute_process(
                COMMAND apt-get update
                COMMAND apt-get install -y libssl-dev
                RESULT_VARIABLE install_result
            )
        else()
            execute_process(
                COMMAND sudo apt-get update
                COMMAND sudo apt-get install -y libssl-dev
                RESULT_VARIABLE install_result
            )
        endif()

        if(NOT install_result EQUAL 0)
            message(FATAL_ERROR "Failed to install libssl-dev. Please install it manually.")
        endif()
    endif()
endif()

find_package(Eigen3 3.1.0 REQUIRED)

option(GUI "Enable GUI support" OFF)
if(GUI)
    find_package(Pangolin REQUIRED)
    add_definitions(-DGUI)
    include_directories(${Pangolin_INCLUDE_DIRS})
endif()

# Check for OS type and request user to install boost libraries if not installed
if(UNIX AND NOT APPLE)
    execute_process(
        COMMAND dpkg -s libboost-all-dev
        RESULT_VARIABLE boost_installed
        OUTPUT_QUIET
        ERROR_QUIET
    )
    if(NOT boost_installed EQUAL 0)
        message(STATUS "libboost-all-dev is not installed. Installing libboost-all-dev...")
        
        # Check if the user is root
        execute_process(
            COMMAND id -u
            OUTPUT_VARIABLE USER_ID
            OUTPUT_STRIP_TRAILING_WHITESPACE
        )
        
        if(USER_ID EQUAL 0)
            execute_process(
                COMMAND apt-get update
                COMMAND apt-get install -y libboost-all-dev
                RESULT_VARIABLE install_result
            )
        else()
            execute_process(
                COMMAND sudo apt-get update
                COMMAND sudo apt-get install -y libboost-all-dev
                RESULT_VARIABLE install_result
            )
        endif()

        if(NOT install_result EQUAL 0)
            message(FATAL_ERROR "Failed to install libboost-all-dev. Please install it manually.")
        endif()
    endif()
endif()


find_package(realsense2)

include_directories(
${PROJECT_SOURCE_DIR}
${PROJECT_SOURCE_DIR}/include
${PROJECT_SOURCE_DIR}/include/CameraModels
${PROJECT_SOURCE_DIR}/Thirdparty/Sophus
${EIGEN3_INCLUDE_DIR}
)

set(CMAKE_LIBRARY_OUTPUT_DIRECTORY ${PROJECT_SOURCE_DIR}/lib)

# Retrieve the latest commit hash
execute_process(
    COMMAND git rev-parse --short HEAD
    OUTPUT_VARIABLE GIT_COMMIT_HASH
    OUTPUT_STRIP_TRAILING_WHITESPACE
)

# Check if the working directory is dirty (has uncommitted changes)
execute_process(
    COMMAND git diff --quiet --exit-code
    RESULT_VARIABLE IS_DIRTY
)

# Append "-dirty" if there are changes
if(IS_DIRTY EQUAL 1)
    set(GIT_COMMIT_HASH "${GIT_COMMIT_HASH}-dirty")
endif()

# Define the preprocessor macro
add_definitions(-DGIT_COMMIT_HASH=\"${GIT_COMMIT_HASH}\")

message(STATUS "Updated GIT_COMMIT_HASH = ${GIT_COMMIT_HASH}")

add_library(${PROJECT_NAME} SHARED
src/System.cc
src/Tracking.cc
src/LocalMapping.cc
src/LoopClosing.cc
src/ORBextractor.cc
src/ORBmatcher.cc
src/FrameDrawer.cc
src/Converter.cc
src/MapPoint.cc
src/KeyFrame.cc
src/Atlas.cc
src/Map.cc
src/MapDrawer.cc
src/Optimizer.cc
src/Frame.cc
src/KeyFrameDatabase.cc
src/Sim3Solver.cc
src/Viewer.cc
src/ImuTypes.cc
src/G2oTypes.cc
src/CameraModels/Pinhole.cpp
src/CameraModels/KannalaBrandt8.cpp
src/OptimizableTypes.cpp
src/MLPnPsolver.cpp
src/GeometricTools.cc
src/TwoViewReconstruction.cc
src/Config.cc
src/Settings.cc
src/CellManager.cc
src/SlimSLAM.cc
include/System.h
include/Tracking.h
include/LocalMapping.h
include/LoopClosing.h
include/ORBextractor.h
include/ORBmatcher.h
include/FrameDrawer.h
include/Converter.h
include/MapPoint.h
include/KeyFrame.h
include/Atlas.h
include/Map.h
include/MapDrawer.h
include/Optimizer.h
include/Frame.h
include/KeyFrameDatabase.h
include/Sim3Solver.h
include/Viewer.h
include/ImuTypes.h
include/G2oTypes.h
include/CameraModels/GeometricCamera.h
include/CameraModels/Pinhole.h
include/CameraModels/KannalaBrandt8.h
include/OptimizableTypes.h
include/MLPnPsolver.h
include/GeometricTools.h
include/TwoViewReconstruction.h
include/SerializationUtils.h
include/Config.h
include/Settings.h
include/CellManager.h
include/FrameSelector.hpp
include/SlimSLAM.hpp
)

# Add DBoW2 library
add_subdirectory(${PROJECT_SOURCE_DIR}/Thirdparty/DBoW2)
include_directories(${PROJECT_SOURCE_DIR}/Thirdparty/DBoW2/include)

# Add g2o library
add_subdirectory(${PROJECT_SOURCE_DIR}/Thirdparty/g2o)
include_directories(${PROJECT_SOURCE_DIR}/Thirdparty/g2o)

# Add target libraries, thirdparty libraries, and OpenCV libraries, and boost serialization
target_link_libraries(
    ${PROJECT_NAME}
    ${OpenCV_LIBS}
    ${EIGEN3_LIBS}
    DBoW2
    g2o
    -lboost_serialization
    -lcrypto
)

if(GUI)
    target_link_libraries(${PROJECT_NAME} ${Pangolin_LIBRARIES})
endif()

# If RealSense SDK is found the library is added and its examples compiled
if(realsense2_FOUND)
    include_directories(${PROJECT_NAME}
    ${realsense_INCLUDE_DIR}
    )
    target_link_libraries(${PROJECT_NAME}
    ${realsense2_LIBRARY}
    )
endif()

# Added Settings for Metrics Keeping
add_definitions(-DREGISTER_TIMES)
add_definitions(-DOASIS)

# Build examples

# RGB-D examples
set(CMAKE_RUNTIME_OUTPUT_DIRECTORY ${PROJECT_SOURCE_DIR}/Examples/RGB-D)

add_executable(rgbd_tum
        Examples/RGB-D/rgbd_tum.cc)
target_link_libraries(rgbd_tum ${PROJECT_NAME})

if(realsense2_FOUND)
    add_executable(rgbd_realsense_D435i
            Examples/RGB-D/rgbd_realsense_D435i.cc)
    target_link_libraries(rgbd_realsense_D435i ${PROJECT_NAME})
endif()


# RGB-D inertial examples
set(CMAKE_RUNTIME_OUTPUT_DIRECTORY ${PROJECT_SOURCE_DIR}/Examples/RGB-D-Inertial)

if(realsense2_FOUND)
    add_executable(rgbd_inertial_realsense_D435i
            Examples/RGB-D-Inertial/rgbd_inertial_realsense_D435i.cc)
    target_link_libraries(rgbd_inertial_realsense_D435i ${PROJECT_NAME})
endif()

#Stereo examples
set(CMAKE_RUNTIME_OUTPUT_DIRECTORY ${PROJECT_SOURCE_DIR}/Examples/Stereo)

add_executable(stereo_kitti
        Examples/Stereo/stereo_kitti.cc)
target_link_libraries(stereo_kitti ${PROJECT_NAME})

add_executable(stereo_euroc
        Examples/Stereo/stereo_euroc.cc)
target_link_libraries(stereo_euroc ${PROJECT_NAME})

add_executable(stereo_tum_vi
        Examples/Stereo/stereo_tum_vi.cc)
target_link_libraries(stereo_tum_vi ${PROJECT_NAME})

if(realsense2_FOUND)
    add_executable(stereo_realsense_t265
            Examples/Stereo/stereo_realsense_t265.cc)
    target_link_libraries(stereo_realsense_t265 ${PROJECT_NAME})

    add_executable(stereo_realsense_D435i
            Examples/Stereo/stereo_realsense_D435i.cc)
    target_link_libraries(stereo_realsense_D435i ${PROJECT_NAME})
endif()

#Monocular examples
set(CMAKE_RUNTIME_OUTPUT_DIRECTORY ${PROJECT_SOURCE_DIR}/Examples/Monocular)

add_executable(mono_tum
        Examples/Monocular/mono_tum.cc)
target_link_libraries(mono_tum ${PROJECT_NAME})

add_executable(mono_kitti
        Examples/Monocular/mono_kitti.cc)
target_link_libraries(mono_kitti ${PROJECT_NAME})

add_executable(mono_euroc
        Examples/Monocular/mono_euroc.cc)
target_link_libraries(mono_euroc ${PROJECT_NAME})

add_executable(mono_tum_vi
        Examples/Monocular/mono_tum_vi.cc)
target_link_libraries(mono_tum_vi ${PROJECT_NAME})

if(realsense2_FOUND)
    add_executable(mono_realsense_t265
            Examples/Monocular/mono_realsense_t265.cc)
    target_link_libraries(mono_realsense_t265 ${PROJECT_NAME})

    add_executable(mono_realsense_D435i
            Examples/Monocular/mono_realsense_D435i.cc)
    target_link_libraries(mono_realsense_D435i ${PROJECT_NAME})
endif()

#Monocular inertial examples
set(CMAKE_RUNTIME_OUTPUT_DIRECTORY ${PROJECT_SOURCE_DIR}/Examples/Monocular-Inertial)

add_executable(mono_inertial_euroc
        Examples/Monocular-Inertial/mono_inertial_euroc.cc)
target_link_libraries(mono_inertial_euroc ${PROJECT_NAME})

add_executable(mono_inertial_tum_vi
        Examples/Monocular-Inertial/mono_inertial_tum_vi.cc)
target_link_libraries(mono_inertial_tum_vi ${PROJECT_NAME})

if(realsense2_FOUND)
    add_executable(mono_inertial_realsense_t265
            Examples/Monocular-Inertial/mono_inertial_realsense_t265.cc)
    target_link_libraries(mono_inertial_realsense_t265 ${PROJECT_NAME})

    add_executable(mono_inertial_realsense_D435i
            Examples/Monocular-Inertial/mono_inertial_realsense_D435i.cc)
    target_link_libraries(mono_inertial_realsense_D435i ${PROJECT_NAME})
endif()

#Stereo Inertial examples
set(CMAKE_RUNTIME_OUTPUT_DIRECTORY ${PROJECT_SOURCE_DIR}/Examples/Stereo-Inertial)

add_executable(stereo_inertial_euroc
        Examples/Stereo-Inertial/stereo_inertial_euroc.cc)
target_link_libraries(stereo_inertial_euroc ${PROJECT_NAME})

add_executable(stereo_inertial_tum_vi
        Examples/Stereo-Inertial/stereo_inertial_tum_vi.cc)
target_link_libraries(stereo_inertial_tum_vi ${PROJECT_NAME})

if(realsense2_FOUND)
    add_executable(stereo_inertial_realsense_t265
            Examples/Stereo-Inertial/stereo_inertial_realsense_t265.cc)
    target_link_libraries(stereo_inertial_realsense_t265 ${PROJECT_NAME})

    add_executable(stereo_inertial_realsense_D435i
            Examples/Stereo-Inertial/stereo_inertial_realsense_D435i.cc)
    target_link_libraries(stereo_inertial_realsense_D435i ${PROJECT_NAME})
endif()

set(CMAKE_RUNTIME_OUTPUT_DIRECTORY ${PROJECT_SOURCE_DIR}/Examples/Calibration)
if(realsense2_FOUND)
    add_executable(recorder_realsense_D435i
            Examples/Calibration/recorder_realsense_D435i.cc)
    target_link_libraries(recorder_realsense_D435i ${PROJECT_NAME})

    add_executable(recorder_realsense_T265
            Examples/Calibration/recorder_realsense_T265.cc)
    target_link_libraries(recorder_realsense_T265 ${PROJECT_NAME})
endif()

#Old examples

# RGB-D examples
set(CMAKE_RUNTIME_OUTPUT_DIRECTORY ${PROJECT_SOURCE_DIR}/Examples_old/RGB-D)

add_executable(rgbd_tum_old
        Examples_old/RGB-D/rgbd_tum.cc)
target_link_libraries(rgbd_tum_old ${PROJECT_NAME})

if(realsense2_FOUND)
    add_executable(rgbd_realsense_D435i_old
            Examples_old/RGB-D/rgbd_realsense_D435i.cc)
    target_link_libraries(rgbd_realsense_D435i_old ${PROJECT_NAME})
endif()


# RGB-D inertial examples
set(CMAKE_RUNTIME_OUTPUT_DIRECTORY ${PROJECT_SOURCE_DIR}/Examples_old/RGB-D-Inertial)

if(realsense2_FOUND)
    add_executable(rgbd_inertial_realsense_D435i_old
            Examples_old/RGB-D-Inertial/rgbd_inertial_realsense_D435i.cc)
    target_link_libraries(rgbd_inertial_realsense_D435i_old ${PROJECT_NAME})
endif()

#Stereo examples
set(CMAKE_RUNTIME_OUTPUT_DIRECTORY ${PROJECT_SOURCE_DIR}/Examples_old/Stereo)

add_executable(stereo_kitti_old
        Examples_old/Stereo/stereo_kitti.cc)
target_link_libraries(stereo_kitti_old ${PROJECT_NAME})

add_executable(stereo_euroc_old
        Examples_old/Stereo/stereo_euroc.cc)
target_link_libraries(stereo_euroc_old ${PROJECT_NAME})

add_executable(stereo_tum_vi_old
        Examples_old/Stereo/stereo_tum_vi.cc)
target_link_libraries(stereo_tum_vi_old ${PROJECT_NAME})

if(realsense2_FOUND)
    add_executable(stereo_realsense_t265_old
            Examples_old/Stereo/stereo_realsense_t265.cc)
    target_link_libraries(stereo_realsense_t265_old ${PROJECT_NAME})

    add_executable(stereo_realsense_D435i_old
            Examples_old/Stereo/stereo_realsense_D435i.cc)
    target_link_libraries(stereo_realsense_D435i_old ${PROJECT_NAME})
endif()

#Monocular examples
set(CMAKE_RUNTIME_OUTPUT_DIRECTORY ${PROJECT_SOURCE_DIR}/Examples_old/Monocular)

add_executable(mono_tum_old
        Examples_old/Monocular/mono_tum.cc)
target_link_libraries(mono_tum_old ${PROJECT_NAME})

add_executable(mono_kitti_old
        Examples_old/Monocular/mono_kitti.cc)
target_link_libraries(mono_kitti_old ${PROJECT_NAME})

add_executable(mono_euroc_old
        Examples_old/Monocular/mono_euroc.cc)
target_link_libraries(mono_euroc_old ${PROJECT_NAME})

add_executable(mono_tum_vi_old
        Examples_old/Monocular/mono_tum_vi.cc)
target_link_libraries(mono_tum_vi_old ${PROJECT_NAME})

if(realsense2_FOUND)
    add_executable(mono_realsense_t265_old
            Examples_old/Monocular/mono_realsense_t265.cc)
    target_link_libraries(mono_realsense_t265_old ${PROJECT_NAME})

    add_executable(mono_realsense_D435i_old
            Examples_old/Monocular/mono_realsense_D435i.cc)
    target_link_libraries(mono_realsense_D435i_old ${PROJECT_NAME})
endif()

#Monocular inertial examples
set(CMAKE_RUNTIME_OUTPUT_DIRECTORY ${PROJECT_SOURCE_DIR}/Examples_old/Monocular-Inertial)

add_executable(mono_inertial_euroc_old
        Examples_old/Monocular-Inertial/mono_inertial_euroc.cc)
target_link_libraries(mono_inertial_euroc_old ${PROJECT_NAME})

add_executable(mono_inertial_tum_vi_old
        Examples_old/Monocular-Inertial/mono_inertial_tum_vi.cc)
target_link_libraries(mono_inertial_tum_vi_old ${PROJECT_NAME})

if(realsense2_FOUND)
    add_executable(mono_inertial_realsense_t265_old
            Examples_old/Monocular-Inertial/mono_inertial_realsense_t265.cc)
    target_link_libraries(mono_inertial_realsense_t265_old ${PROJECT_NAME})

    add_executable(mono_inertial_realsense_D435i_old
            Examples_old/Monocular-Inertial/mono_inertial_realsense_D435i.cc)
    target_link_libraries(mono_inertial_realsense_D435i_old ${PROJECT_NAME})
endif()

#Stereo Inertial examples
set(CMAKE_RUNTIME_OUTPUT_DIRECTORY ${PROJECT_SOURCE_DIR}/Examples_old/Stereo-Inertial)

add_executable(stereo_inertial_euroc_old
        Examples_old/Stereo-Inertial/stereo_inertial_euroc.cc)
target_link_libraries(stereo_inertial_euroc_old ${PROJECT_NAME})

add_executable(stereo_inertial_tum_vi_old
        Examples_old/Stereo-Inertial/stereo_inertial_tum_vi.cc)
target_link_libraries(stereo_inertial_tum_vi_old ${PROJECT_NAME})

if(realsense2_FOUND)
    add_executable(stereo_inertial_realsense_t265_old
            Examples_old/Stereo-Inertial/stereo_inertial_realsense_t265.cc)
    target_link_libraries(stereo_inertial_realsense_t265_old ${PROJECT_NAME})

    add_executable(stereo_inertial_realsense_D435i_old
            Examples_old/Stereo-Inertial/stereo_inertial_realsense_D435i.cc)
    target_link_libraries(stereo_inertial_realsense_D435i_old ${PROJECT_NAME})
endif()
