import nodeTimingTest from './NodeTiming.test';
import phoneTest from './Phone.test';
import abilityTest from './Ability.test';

export default function testsuite() {
  abilityTest();
  nodeTimingTest();
  phoneTest();
}

