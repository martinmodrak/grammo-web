module CompilerTests exposing (suite)

import Compiler exposing (CompileResult(..))
import Expect
import Json.Decode as Decode
import Json.Encode as Encode
import Test exposing (Test, describe, test)


sampleCode : String
sampleCode =
    "sample code"


sampleError : String
sampleError =
    "sample error"


sampleStepError : String
sampleStepError =
    "sample step error"


payload : Encode.Value -> List Encode.Value -> Encode.Value
payload error results =
    Encode.object
        [ ( "error", error )
        , ( "steps"
          , Encode.list
                (\( i, result ) ->
                    Encode.object
                        [ ( "label", Encode.string ("step " ++ String.fromInt i) )
                        , ( "result", result )
                        ]
                )
                (List.indexedMap Tuple.pair results)
          )
        ]


textResult : String -> String -> Encode.Value
textResult kind text =
    Encode.object [ ( "kind", Encode.string kind ), ( "text", Encode.string text ) ]


stanResult : String -> Encode.Value -> Encode.Value
stanResult code errors =
    Encode.object
        [ ( "kind", Encode.string "stan" )
        , ( "code", Encode.string code )
        , ( "errors", errors )
        ]


decode : Encode.Value -> Result Decode.Error CompileResult
decode =
    Decode.decodeValue Compiler.decoder


suite : Test
suite =
    describe "Compiler.decoder"
        [ test "ok: last step is shown" <|
            \_ ->
                decode (payload Encode.null [ textResult "text" "earlier", stanResult sampleCode Encode.null ])
                    |> Expect.equal (Ok (Compiled { code = sampleCode, warnings = [] }))
        , test "ok: text and dot kinds show their text" <|
            \_ ->
                [ decode (payload Encode.null [ textResult "text" sampleCode ])
                , decode (payload Encode.null [ textResult "dot" sampleCode ])
                ]
                    |> Expect.equal
                        [ Ok (Compiled { code = sampleCode, warnings = [] })
                        , Ok (Compiled { code = sampleCode, warnings = [] })
                        ]
        , test "error: last step not reached" <|
            \_ ->
                decode (payload (Encode.string sampleError) [ textResult "text" "earlier", Encode.null ])
                    |> Expect.equal (Ok (Failed [ sampleError ]))
        , test "error: no steps at all" <|
            \_ ->
                decode (payload (Encode.string sampleError) [])
                    |> Expect.equal (Ok (Failed [ sampleError ]))
        , test "warnings: errors attached to the last step keep the code" <|
            \_ ->
                decode (payload Encode.null [ stanResult sampleCode (Encode.string sampleStepError) ])
                    |> Expect.equal (Ok (Compiled { code = sampleCode, warnings = [ sampleStepError ] }))
        , test "warnings: top-level error comes before step errors" <|
            \_ ->
                decode (payload (Encode.string sampleError) [ stanResult sampleCode (Encode.string sampleStepError) ])
                    |> Expect.equal (Ok (Compiled { code = sampleCode, warnings = [ sampleError, sampleStepError ] }))
        , test "unknown kind is not a decode error" <|
            \_ ->
                decode
                    (payload (Encode.string sampleError)
                        [ Encode.object [ ( "kind", Encode.string "future" ) ] ]
                    )
                    |> Expect.equal (Ok (Failed [ sampleError ]))
        , describe "malformed payloads"
            [ test "no error and no result in the last step" <|
                \_ ->
                    decode (payload Encode.null [ textResult "text" "earlier", Encode.null ])
                        |> Expect.err
            , test "missing field" <|
                \_ ->
                    decode (Encode.object [ ( "error", Encode.null ) ])
                        |> Expect.err
            , test "known kind with a missing field" <|
                \_ ->
                    decode (payload Encode.null [ Encode.object [ ( "kind", Encode.string "stan" ) ] ])
                        |> Expect.err
            , test "field of the wrong type" <|
                \_ ->
                    decode (payload (Encode.int 1) [])
                        |> Expect.err
            , test "not an object" <|
                \_ ->
                    decode (Encode.string sampleCode)
                        |> Expect.err
            ]
        , test "fromValue reports a malformed payload as a failure" <|
            \_ ->
                case Compiler.fromValue (payload Encode.null []) of
                    Failed [ message ] ->
                        String.contains "Unexpected response" message
                            |> Expect.equal True

                    other ->
                        Expect.fail ("Expected a single failure, got: " ++ Debug.toString other)
        ]
