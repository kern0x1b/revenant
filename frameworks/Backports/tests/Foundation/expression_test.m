#import "check.h"

int main(int argc, char **argv)
{
    NSExpression *expression = [NSExpression expressionForConstantValue:@7];
    [expression allowEvaluation];
    id value = [expression expressionValueWithObject:nil context:nil];
    NSNumber *expected = @7;
    revenant_check([value isEqual:expected], "allowEvaluation leaves the expression evaluable", [NSString stringWithFormat:@"%@", value]);
    return revenant_finish();
}
