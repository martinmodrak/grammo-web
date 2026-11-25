module CompilerTests exposing (suite)

import Compiler exposing (CompileResult, StepOutput(..))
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


step : Int -> Maybe StepOutput -> Compiler.Step
step i output =
    { label = "step " ++ String.fromInt i, output = output }


suite : Test
suite =
    describe "Compiler"
        [ test "all steps are kept, in order" <|
            \_ ->
                decode
                    (payload Encode.null
                        [ textResult "text" sampleCode
                        , textResult "dot" sampleCode
                        , stanResult sampleCode Encode.null
                        ]
                    )
                    |> Expect.equal
                        (Ok
                            { steps =
                                [ step 0 (Just (Text sampleCode))
                                , step 1 (Just (Dot sampleCode))
                                , step 2 (Just (Stan { code = sampleCode, errors = Nothing }))
                                ]
                            , diagnostics = []
                            }
                        )
        , test "steps not reached have no output; the error is a diagnostic" <|
            \_ ->
                decode (payload (Encode.string sampleError) [ textResult "text" sampleCode, Encode.null ])
                    |> Expect.equal
                        (Ok
                            { steps = [ step 0 (Just (Text sampleCode)), step 1 Nothing ]
                            , diagnostics = [ sampleError ]
                            }
                        )
        , test "stan step errors follow the top-level error, labelled" <|
            \_ ->
                decode
                    (payload (Encode.string sampleError)
                        [ stanResult sampleCode Encode.null
                        , stanResult sampleCode (Encode.string sampleStepError)
                        ]
                    )
                    |> Result.map .diagnostics
                    |> Expect.equal (Ok [ sampleError, "step 1: " ++ sampleStepError ])
        , test "no steps at all" <|
            \_ ->
                decode (payload (Encode.string sampleError) [])
                    |> Expect.equal (Ok { steps = [], diagnostics = [ sampleError ] })
        , test "unknown kind is not a decode error" <|
            \_ ->
                decode (payload Encode.null [ Encode.object [ ( "kind", Encode.string "future" ) ] ])
                    |> Result.map .steps
                    |> Expect.equal (Ok [ step 0 (Just (Unknown "future")) ])
        , test "stepText" <|
            \_ ->
                [ Text "a", Dot "b", Stan { code = "c", errors = Just "e" }, Unknown "future" ]
                    |> List.map Compiler.stepText
                    |> Expect.equal [ Just "a", Just "b", Just "c", Nothing ]
        , describe "malformed payloads"
            [ test "missing field" <|
                \_ ->
                    decode (Encode.object [ ( "error", Encode.null ) ])
                        |> Expect.err
            , test "step without a label" <|
                \_ ->
                    decode (Encode.object [ ( "error", Encode.null ), ( "steps", Encode.list identity [ Encode.object [ ( "result", Encode.null ) ] ] ) ])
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
        , test "fromValue reports a malformed payload as a diagnostic" <|
            \_ ->
                case Compiler.fromValue (Encode.string sampleCode) of
                    { steps, diagnostics } ->
                        case ( steps, diagnostics ) of
                            ( [], [ message ] ) ->
                                String.contains "Unexpected response" message
                                    |> Expect.equal True

                            other ->
                                Expect.fail ("Expected one diagnostic and no steps, got: " ++ Debug.toString other)
        ]
