module Compiler exposing
    ( CompileResult
    , Diagnostic
    , Step
    , StepOutput(..)
    , decoder
    , fromValue
    , stepText
    )

import Json.Decode as Decode exposing (Decoder)
import Json.Encode as Encode


type alias Diagnostic =
    String


{-| All steps in pipeline order, and every error to show the user.
-}
type alias CompileResult =
    { steps : List Step
    , diagnostics : List Diagnostic
    }


{-| `output` is `Nothing` when compilation stopped before reaching the step.
-}
type alias Step =
    { label : String
    , output : Maybe StepOutput
    }


{-| `Unknown` keeps the decoder working when the compiler adds a kind this
frontend does not know yet. It holds the kind's name.
-}
type StepOutput
    = Text String
    | Dot String
    | Stan { code : String, errors : Maybe String }
    | Unknown String


{-| Decodes

    { error : string | null
    , steps : [ { label : string, result : null | { kind : string, ... } } ]
    }

Diagnostics are the top-level `error`, followed by the errors attached to any
`stan` step, each prefixed with its step's label.

-}
decoder : Decoder CompileResult
decoder =
    Decode.map2 fromFields
        (Decode.field "error" (Decode.nullable Decode.string))
        (Decode.field "steps" (Decode.list stepDecoder))


stepDecoder : Decoder Step
stepDecoder =
    Decode.map2 Step
        (Decode.field "label" Decode.string)
        (Decode.field "result" (Decode.nullable stepOutputDecoder))


stepOutputDecoder : Decoder StepOutput
stepOutputDecoder =
    Decode.field "kind" Decode.string
        |> Decode.andThen
            (\kind ->
                case kind of
                    "text" ->
                        Decode.map Text (Decode.field "text" Decode.string)

                    "dot" ->
                        Decode.map Dot (Decode.field "text" Decode.string)

                    "stan" ->
                        Decode.map2 (\code errors -> Stan { code = code, errors = errors })
                            (Decode.field "code" Decode.string)
                            (Decode.field "errors" (Decode.nullable Decode.string))

                    other ->
                        Decode.succeed (Unknown other)
            )


fromFields : Maybe String -> List Step -> CompileResult
fromFields error steps =
    { steps = steps
    , diagnostics = List.filterMap identity [ error ] ++ List.filterMap stepError steps
    }


stepError : Step -> Maybe Diagnostic
stepError step =
    case step.output of
        Just (Stan { errors }) ->
            Maybe.map (\message -> step.label ++ ": " ++ message) errors

        _ ->
            Nothing


{-| The text to show for a step's output, or `Nothing` for a kind this frontend
cannot display.
-}
stepText : StepOutput -> Maybe String
stepText output =
    case output of
        Text text ->
            Just text

        Dot text ->
            Just text

        Stan { code } ->
            Just code

        Unknown _ ->
            Nothing


{-| Turns whatever arrived through the port into a result. A payload that does
not match the contract is reported to the user as a diagnostic with no steps.
-}
fromValue : Encode.Value -> CompileResult
fromValue value =
    case Decode.decodeValue decoder value of
        Ok result ->
            result

        Err error ->
            { steps = []
            , diagnostics = [ "Unexpected response from the compiler:\n" ++ Decode.errorToString error ]
            }
