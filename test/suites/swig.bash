SUITE_swig_PROBE() {
    if ! command -v swig >/dev/null 2>&1; then
        echo "swig not available"
    fi
}

SUITE_swig_SETUP() {
    unset CCACHE_NODIRECT

    mkdir -p src out/py out/cs
    cat <<EOF >src/point.h
struct Point { int x; int y; };
enum Color { Red, Green };
EOF
    cat <<EOF >src/example.i
%module example
%{
#include "point.h"
%}
%include "point.h"
EOF
    backdate src/point.h src/example.i
}

swig_python() {
    $CCACHE swig -python -c++ -Isrc -outdir out/py -o out/py/example_wrap.cxx "$@" src/example.i
}

swig_csharp() {
    $CCACHE swig -csharp -c++ -Isrc -outdir out/cs -o out/cs/example_wrap.cxx src/example.i
}

SUITE_swig() {
    # -------------------------------------------------------------------------
    TEST "Base case"

    swig_python
    expect_stat direct_cache_hit 0
    expect_stat preprocessed_cache_hit 0
    expect_stat cache_miss 1
    cp out/py/example_wrap.cxx reference_wrap.cxx
    cp out/py/example.py reference.py

    rm -rf out/py/*
    swig_python
    expect_stat direct_cache_hit 1
    expect_stat preprocessed_cache_hit 0
    expect_stat cache_miss 1
    expect_equal_content out/py/example_wrap.cxx reference_wrap.cxx
    expect_equal_content out/py/example.py reference.py

    # -------------------------------------------------------------------------
    TEST "Preprocessor mode"

    CCACHE_NODIRECT=1 swig_python
    expect_stat preprocessed_cache_hit 0
    expect_stat cache_miss 1
    cp out/py/example.py reference.py

    rm -rf out/py/*
    CCACHE_NODIRECT=1 swig_python
    expect_stat preprocessed_cache_hit 1
    expect_stat cache_miss 1
    expect_equal_content out/py/example.py reference.py

    # -------------------------------------------------------------------------
    TEST "One output file per class"

    swig_csharp
    expect_stat cache_miss 1
    expect_file_count 5 '*' out/cs

    rm -rf out/cs/*
    swig_csharp
    expect_stat direct_cache_hit 1
    expect_stat cache_miss 1
    expect_file_count 5 '*' out/cs
    expect_exists out/cs/Point.cs
    expect_exists out/cs/Color.cs
    expect_exists out/cs/examplePINVOKE.cs

    # -------------------------------------------------------------------------
    TEST "Changed included file"

    swig_python
    expect_stat cache_miss 1

    echo "struct Size { int w; };" >>src/point.h
    backdate src/point.h
    swig_python
    expect_stat direct_cache_hit 0
    expect_stat cache_miss 2
    expect_contains out/py/example.py "class Size"

    swig_python
    expect_stat direct_cache_hit 1
    expect_stat cache_miss 2

    # -------------------------------------------------------------------------
    TEST "Changed define"

    swig_python
    swig_python -DFOO
    expect_stat cache_miss 1
    expect_stat preprocessed_cache_hit 1

    # -------------------------------------------------------------------------
    TEST "Paths relative to base directory"

    mkdir dir1 dir2
    cp -r src dir1
    cp -r src dir2
    backdate dir1/src/* dir2/src/*
    mkdir -p dir1/out/py dir2/out/py

    cd dir1
    CCACHE_BASEDIR="$(pwd)" $CCACHE swig -python -c++ "-I$(pwd)/src" -outdir "$(pwd)/out/py" -o "$(pwd)/out/py/example_wrap.cxx" "$(pwd)/src/example.i"
    expect_stat cache_miss 1

    cd ../dir2
    CCACHE_BASEDIR="$(pwd)" $CCACHE swig -python -c++ "-I$(pwd)/src" -outdir "$(pwd)/out/py" -o "$(pwd)/out/py/example_wrap.cxx" "$(pwd)/src/example.i"
    expect_stat direct_cache_hit 1
    expect_stat cache_miss 1
    expect_exists out/py/example.py
    expect_equal_content out/py/example.py ../dir1/out/py/example.py

    # -------------------------------------------------------------------------
    TEST "SWIG error"

    echo "garbage(" >>src/example.i
    backdate src/example.i
    swig_python 2>/dev/null
    expect_stat compile_failed 1
    expect_stat cache_miss 0

    # -------------------------------------------------------------------------
    TEST "Unsupported options"

    $CCACHE swig -python -c++ -Isrc -MM src/example.i >/dev/null
    expect_stat unsupported_compiler_option 1

    $CCACHE swig -python -c++ -Isrc -outdir out/py src/example.i
    expect_stat unsupported_compiler_option 2
    expect_stat cache_miss 0
}
